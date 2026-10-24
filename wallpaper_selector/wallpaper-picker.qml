// ─────────────────────────────────────────────────────────────────────────────
// wallpaper-picker.qml
//
// Selector flotante de wallpapers para Quickshell + Hyprland
//
// USO:
//   qs -p /ruta/wallpaper-picker.qml
//   La carpeta se configura en Config → Wallpaper, o en wallpaper.conf.
//
// CONTROLES:
//   ← →  /  Scroll         Navegar entre wallpapers
//   Enter / Doble clic     Aplicar wallpaper (cierra al terminar el script)
//   Clic simple            Seleccionar sin aplicar
//   Esc                    Cerrar menú de orden si está abierto, si no cierra todo
// ─────────────────────────────────────────────────────────────────────────────

import "."
import quickshell 1.0
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland
import QtQuick.Effects

ShellRoot {
    id: root

    // ── Configuración: instancia única ────────────────────────────────────────
    readonly property string lockFile: {
        var runtimeDir = Quickshell.env("XDG_RUNTIME_DIR");
        if (runtimeDir) return runtimeDir + "/qs-wallpaper-picker.lock";
        var user = Quickshell.env("USER") || "user";
        return "/dev/shm/qs-wallpaper-picker-" + user + ".lock";
    }
    readonly property string windowTitle: "qs-wallpaper-picker"
    readonly property string homeDir:     Quickshell.env("HOME")

    // ── Lectura directa de wallpaper.conf (proceso separado del main shell) ──
    // El picker corre con `qs -p` y por lo tanto Quickshell.shellDir apunta
    // a wallpaper_selector/, no al root de quickshell. El singleton
    // WallpaperConfig no es fiable desde acá; leemos el .conf por nuestra
    // cuenta con ruta absoluta (HOME-relative) y escribimos con _persistKey.
    readonly property string _configPath: homeDir + "/.config/quickshell/config/wallpaper.conf"
    property string _loadedWallpaperDir: "~/wallpapers"
    property string _loadedSortOrder:    "name_asc"
    property string _loadedTransitionType: "fade"
    property var    _loadedRecents:      []

    // Boot único: arranca el listado solo una vez (después de cargar el .conf).
    property bool _booted: false

    FileView {
        id: _configView
        path: root._configPath
        preload: true
        watchChanges: true
        printErrors: false
        onLoaded: {
            // Mini-parser INI inline (el wallpaper_selector/qmldir no expone
            // ConfigIO; evitamos la dependencia y queda self-contained).
            var lines = (text() || "").split("\n")
            var parsed = ({})
            for (var i = 0; i < lines.length; i++) {
                var line = lines[i].trim()
                if (line === "" || line.charAt(0) === "#") continue
                var eq = line.indexOf("=")
                if (eq < 0) continue
                parsed[line.substring(0, eq).trim()] = line.substring(eq + 1).trim()
            }
            root._loadedWallpaperDir = parsed.wallpaperDir || "~/wallpapers"
            root._loadedSortOrder    = parsed.sortOrder    || "date_desc"
            root._loadedTransitionType = parsed.transitionType || "fade"
            var rs = String(parsed.recents || "")
            root._loadedRecents = rs
                ? rs.split("|").map(function(s) { return s.trim() })
                          .filter(function(s) { return s !== "" })
                : []
            root._bootFromParsed()
        }
        onLoadFailed: {
            // Sin .conf: bootear con defaults
            root._bootFromParsed()
        }
        onFileChanged: reload()
    }

    // ── Resolución de wallpaperDir y variables XDG ────────────────────────
    FileView {
        id: xdgDirsFile
        path: homeDir + "/.config/user-dirs.dirs"
    }

    readonly property var xdgDirs: {
        var dirs = {}
        var home = homeDir || ""
        if (xdgDirsFile.text() !== "") {
            var lines = xdgDirsFile.text().split("\n")
            for (var i = 0; i < lines.length; i++) {
                var line = lines[i].trim()
                var match = line.match(/^XDG_([A-Z_]+)_DIR\s*=\s*"([^"]+)"/)
                if (match) {
                    var val = match[2].replace("$HOME", home).replace("${HOME}", home)
                    dirs[match[1]] = val
                }
            }
        }
        return dirs
    }

    function resolvePath(path) {
        if (!path) return ""
        var p = path.trim()
        var home = homeDir || ""

        if (p === "~") return home
        if (p.startsWith("~/")) {
            p = home + p.substring(1)
        }
        p = p.replace(/\$HOME/g, home).replace(/\$\{HOME\}/g, home)

        for (var key in xdgDirs) {
            var val = xdgDirs[key]
            var regex = new RegExp("\\$XDG_" + key + "_DIR", "g")
            var regexCurly = new RegExp("\\$\\{XDG_" + key + "_DIR\\}", "g")
            p = p.replace(regex, val).replace(regexCurly, val)
        }
        p = p.replace(/\$([A-Za-z0-9_]+)/g, function(match, name) {
            var envVal = Quickshell.env(name)
            return envVal ? envVal : match
        })
        return p
    }

    readonly property string wallpaperDir: {
        return resolvePath(_loadedWallpaperDir || "")
    }

    // Los wallpapers recientes se persisten en wallpaper.conf vía
    // _persistKey (ver más abajo); antes vivían en sort-pref.txt.

    // ── Configuración: carrusel ───────────────────────────────────────────────
    readonly property int visibleCount: 5      // wallpapers visibles a la vez
    readonly property int thumbW:       172    // ancho de cada card (px)
    readonly property int thumbH:       126    // alto del thumbnail (px)
    readonly property int cardSpacing:  12     // separación entre cards (px)
    readonly property int recentThumbW: thumbW // ancho de cards en sección recientes (px)

    // ── Estado ────────────────────────────────────────────────────────────────
    property var    wallpaperFiles:   []
    // recentWallpapers binding sobre _loadedRecents (validación onCompleted).
    property var    recentWallpapers: _loadedRecents.slice(0, 3)
    // currentSort binding sobre _loadedSortOrder (sigue cambios del .conf).
    property string currentSort:      _loadedSortOrder
    property bool   sortMenuOpen:     false
    // currentTransition binding sobre _loadedTransitionType.
    property string currentTransition: _loadedTransitionType
    property bool   transitionMenuOpen: false
    // Monitor objetivo para aplicar el wallpaper
    property string selectedTargetMonitor: (typeof Hyprland !== "undefined" && Hyprland.focusedMonitor && Hyprland.focusedMonitor.name) ? Hyprland.focusedMonitor.name : "all"
    property bool   monitorMenuOpen:    false
    // Diferir thumbnails para que la UI cargue y anime de una sin lectura de disco.
    property bool   _showThumbs: false

    Timer {
        interval: 650
        running: true
        onTriggered: _showThumbs = true
    }

    // ── Opciones de orden ─────────────────────────────────────────────────────
    // labelKey en lugar de label literal: resolución reactiva en delegate.
    readonly property var sortOptions: [
        { id: "name_asc",  labelKey: "wallpaper.sort.name_asc"  },
        { id: "name_desc", labelKey: "wallpaper.sort.name_desc" },
        { id: "date_desc", labelKey: "wallpaper.sort.date_desc" },
        { id: "date_asc",  labelKey: "wallpaper.sort.date_asc"  },
        { id: "random",    labelKey: "wallpaper.sort.random"    },
    ]

    readonly property var transitionOptions: [
        { id: "simple",      labelKey: "config.wallpaper.transition_simple"      },
        { id: "fade",        labelKey: "config.wallpaper.transition_fade"        },
        { id: "slide_left",  labelKey: "config.wallpaper.transition_slide_left"  },
        { id: "slide_right", labelKey: "config.wallpaper.transition_slide_right" },
        { id: "slide_up",    labelKey: "config.wallpaper.transition_slide_up"    },
        { id: "slide_down",  labelKey: "config.wallpaper.transition_slide_down"  },
        { id: "wipe_left",   labelKey: "config.wallpaper.transition_wipe_left"   },
        { id: "wipe_right",  labelKey: "config.wallpaper.transition_wipe_right"  },
        { id: "wipe_up",     labelKey: "config.wallpaper.transition_wipe_up"     },
        { id: "wipe_down",   labelKey: "config.wallpaper.transition_wipe_down"   },
    ]

    // ── Helpers ───────────────────────────────────────────────────────────────
    function esc(s) { return "'" + s.replace(/'/g, "'\\''") + "'" }

    // Construye comando shell: test -f para cada path, echo solo los que existen.
    // Si la carpeta wallpaperDir no existe → emite nada → recientes = [].
    function buildValidateCmd(paths) {
        if (paths.length === 0) return "true"
        var parts = ["test -d " + esc(wallpaperDir) + " || exit 0"]
        for (var i = 0; i < paths.length; i++)
            parts.push("test -f " + esc(paths[i]) + " && echo " + esc(paths[i]))
        return parts.join("; ")
    }

    // Arranca el listado tras parsear el .conf (llamado una sola vez desde
    // FileView.onLoaded/onLoadFailed). Si hay recientes los valida primero.
    function _bootFromParsed() {
        if (root._booted) return
        root._booted = true
        if (wallpaperDir !== "" && _loadedRecents.length > 0) {
            validateRecentsProc.validateCmd = buildValidateCmd(_loadedRecents)
            validateRecentsProc.running      = true
        } else {
            listProc.cmd     = buildCmd()
            listProc.running = true
        }
    }

    // Modifica la línea `key = value` en wallpaper.conf (regex replacement).
    // Si la línea no existe, la agrega al final del archivo.
    function _persistKey(key, value) {
        var t = _configView.text()
        var re = new RegExp("^" + key + "\\s*=.*$", "m")
        var newLine = key + " = " + value
        if (re.test(t)) t = t.replace(re, newLine)
        else            t = t.trimEnd() + "\n\n" + newLine + "\n"
        _configView.setText(t)
    }

    // Agrega path al inicio de recientes, elimina duplicados, recorta a 15.
    // Persiste en wallpaper.conf vía _persistKey.
    function addToRecents(path) {
        var updated = [path]
        for (var i = 0; i < _loadedRecents.length && updated.length < 15; i++) {
            if (_loadedRecents[i] !== path)
                updated.push(_loadedRecents[i])
        }
        _loadedRecents = updated
        _persistKey("recents", updated.join("|"))
    }

    // Aplica wallpaper (añade a recientes + lanza script + muestra overlay)
    function applyWallpaper(path) {
        if (wallpaperProc.wasStarted) return
        addToRecents(path)
        var args = [homeDir + "/.config/hypr/scripts/wallpaper.sh"]
        if (root.selectedTargetMonitor === "all") {
            args.push("--all")
        } else if (root.selectedTargetMonitor !== "") {
            args.push("-m", root.selectedTargetMonitor)
        }
        args.push(path)
        wallpaperProc.command = args
        wallpaperProc.targetPath = path
        wallpaperProc.wasStarted = true
        wallpaperProc.running    = true
        applyOverlay.visible     = true
    }

    function sortLabel() {
        for (var i = 0; i < sortOptions.length; i++)
            if (sortOptions[i].id === currentSort) return I18n.t(sortOptions[i].labelKey)
        return I18n.t("wallpaper.sort.button")
    }

    function transitionLabel() {
        for (var i = 0; i < transitionOptions.length; i++)
            if (transitionOptions[i].id === currentTransition) return I18n.t(transitionOptions[i].labelKey)
        return I18n.t("config.wallpaper.transition_type")
    }

    // Construye el comando find+pipe según el criterio activo.
    // Se escapa la ruta con comillas simples + replace de ' por '\''.
    function buildCmd() {
        var esc  = "'" + wallpaperDir.replace(/'/g, "'\\''") + "'"
        var base = "find " + esc +
                   " -type f ! -path '*/.*' \\( -iname '*.jpg' -o -iname '*.jpeg'" +
                   " -o -iname '*.png' -o -iname '*.webp'" +
                   " -o -iname '*.gif' -o -iname '*.bmp' \\)"
        switch (currentSort) {
            case "name_asc":  return base + " | sort"
            case "name_desc": return base + " | sort -r"
            // find -printf emite "timestamp ruta\n"; sort -n por timestamp; cut elimina timestamp
            case "date_desc": return base + " -printf '%T@ %p\\n' | sort -rn | cut -d' ' -f2-"
            case "date_asc":  return base + " -printf '%T@ %p\\n' | sort  -n | cut -d' ' -f2-"
            case "random":    return base + " | shuf"
            default:          return base + " | sort"
        }
    }

    // Cambia el criterio: persiste en wallpaper.conf (currentSort es binding → se actualiza solo).
    function changeSort(newSort) {
        sortMenuOpen = false
        if (_loadedSortOrder !== newSort) {
            _loadedSortOrder = newSort
            _persistKey("sortOrder", newSort)
        }
        wallpaperFiles        = []
        if (typeof pickerCard !== "undefined") pickerCard.globalIndex = recentWallpapers.length
        listProc.running      = false
        reloadTimer.restart()
    }

    // Cambia la transición: persiste en wallpaper.conf (currentTransition es binding → se actualiza solo).
    function changeTransition(newTransition) {
        transitionMenuOpen = false
        if (_loadedTransitionType !== newTransition) {
            _loadedTransitionType = newTransition
            _persistKey("transitionType", newTransition)
        }
    }

    // ── Validar que los recientes aún existen ────────────────────────────────
    // Filtra los paths de _loadedRecents y descarta los borrados.
    // Si cambió la lista, actualiza _loadedRecents y persiste en wallpaper.conf.
    Process {
        id: validateRecentsProc
        property string validateCmd: ""
        property var    validPaths:   []
        command: ["/bin/sh", "-c", validateCmd]
        running: false
        stdout: SplitParser {
            onRead: line => {
                var p = line.trim()
                if (p !== "") validateRecentsProc.validPaths.push(p)
            }
        }
        onRunningChanged: {
            if (!running) {
                // Si se filtraron paths inexistentes, persistir el cambio
                if (validPaths.length !== _loadedRecents.length) {
                    _loadedRecents = validPaths.slice()
                    _persistKey("recents", _loadedRecents.join("|"))
                }
                validPaths = []
                // Iniciar listado principal
                listProc.cmd     = buildCmd()
                listProc.running = true
            }
        }
    }

    // ── Timer para relanzar listProc tras detenerlo ───────────────────────────
    Timer {
        id: reloadTimer
        interval: 40
        repeat:   false
        onTriggered: {
            if (wallpaperDir !== "") {
                listProc.cmd     = buildCmd()
                listProc.running = true
            }
        }
    }

    // ── Listado de archivos ───────────────────────────────────────────────────
    // cmd se asigna explícitamente antes de running = true para evitar que la
    // expresión de command se recalcule mientras el proceso corre.
    Process {
        id: listProc
        property string cmd: ""
        property var _tempFiles: []
        command: ["/bin/sh", "-c", cmd]
        running: false
        stdout: SplitParser {
            onRead: line => {
                var p = line.trim()
                if (p !== "") {
                    listProc._tempFiles.push(p)
                }
            }
        }
        onRunningChanged: {
            if (running) {
                _tempFiles = []
            } else {
                root.wallpaperFiles = _tempFiles
            }
        }
    }

    // ── Aplicar wallpaper ─────────────────────────────────────────────────────
    Process {
        id: wallpaperProc
        property string targetPath: ""
        property bool   wasStarted: false
        command: {
            var args = [homeDir + "/.config/hypr/scripts/wallpaper.sh"]
            if (root.selectedTargetMonitor === "all") {
                args.push("--all")
            } else if (root.selectedTargetMonitor !== "") {
                args.push("-m", root.selectedTargetMonitor)
            }
            args.push(targetPath)
            return args
        }
        running: false
        onRunningChanged: {
            if (!running && wasStarted)
                closePicker()
        }
    }

    // ── Instancia única ───────────────────────────────────────────────────────
    Process {
        id: lockRemove
        command: ["/bin/sh", "-c", "rm -f " + lockFile]
        running: false
        onRunningChanged: if (!running) Qt.quit()
    }

    function closePicker() {
        if (typeof pickerCard !== "undefined") pickerCard.isLoaded = false
        closeTimer.start()
    }

    Timer {
        id: closeTimer
        interval: 700
        repeat: false
        onTriggered: lockRemove.running = true
    }

    // Lockfile PID-aware: stale locks (PID muerto) se descartan. Evita el bug
    // de "no abre" tras un crash que dejó el archivo vacío en /dev/shm.
    Process {
        id: lockCheck
        command: ["/bin/sh", "-c",
            "L='" + lockFile + "'; " +
            "if [ -f \"$L\" ] && PID=$(cat \"$L\" 2>/dev/null) && [ -n \"$PID\" ] && kill -0 \"$PID\" 2>/dev/null && grep -q 'wallpaper-picker' \"/proc/$PID/cmdline\" 2>/dev/null; then " +
            "  echo exists; " +
            "else " +
            "  echo \"$PPID\" > \"$L\"; echo new; " +
            "fi"]
        running: true
        stdout: SplitParser {
            onRead: line => { if (line.trim() === "exists") Qt.quit() }
        }
    }

    // ── Ventana ───────────────────────────────────────────────────────────────
    PanelWindow {
        id: win

        screen: {
            var fName = (typeof Hyprland !== "undefined" && Hyprland.focusedMonitor && Hyprland.focusedMonitor.name) ? Hyprland.focusedMonitor.name : ""
            if (fName !== "") {
                var screens = Quickshell.screens || []
                for (var i = 0; i < screens.length; i++) {
                    if (screens[i] && screens[i].name === fName) return screens[i]
                }
            }
            return (Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0] : null
        }

        // Layer shell: siempre encima, en todos los workspaces
        WlrLayershell.layer:         WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        WlrLayershell.namespace:     "qs-wallpaper-picker"
        exclusionMode:               ExclusionMode.Ignore

        // Pantalla completa transparente → detectar clic fuera
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"

        Component.onCompleted: wallList.forceActiveFocus()

        // Clic fuera de la tarjeta cierra
        MouseArea {
            anchors.fill: parent
            onClicked:    closePicker()
        }

        // ── Tarjeta en la parte inferior ──────────────────────────────────────
        Item {
            id: pickerCard

            property bool isLoaded: false
            property int  globalIndex: recentWallpapers.length

            onGlobalIndexChanged: {
                if (globalIndex < recentWallpapers.length) {
                    wallList.positionViewAtBeginning()
                } else if (globalIndex - recentWallpapers.length < wallpaperFiles.length) {
                    wallList.positionViewAtIndex(globalIndex - recentWallpapers.length, ListView.Contain)
                }
            }

            // Mostrar tarjeta de inmediato; thumbnails cargan asíncronos
            Component.onCompleted: isLoaded = true

            anchors {
                bottom: parent.bottom
                bottomMargin: isLoaded ? -18 : -350
                left: parent.left
                right: parent.right
                leftMargin: parent.width / 12
                rightMargin: parent.width / 12
            }
            height: 280

            Behavior on anchors.bottomMargin {
                NumberAnimation { duration: 700; easing.type: Easing.OutExpo }
            }

            focus: true

            // Cierra los menús desplegables al hacer clic en un área vacía de la tarjeta
            MouseArea {
                anchors.fill: parent
                z: -1
                onClicked: {
                    monitorMenuOpen = false
                    sortMenuOpen = false
                    transitionMenuOpen = false
                }
            }

            Keys.onEscapePressed: {
                if (monitorMenuOpen) monitorMenuOpen = false
                else if (sortMenuOpen) sortMenuOpen = false
                else if (transitionMenuOpen) transitionMenuOpen = false
                else closePicker()
            }

            // Fondo con blur / vidrio
            Rectangle {
                anchors.fill: parent
                radius: 18
                color: Qt.hsva(
                    Theme.surface.hsvHue,
                    Math.min(1, Theme.surface.hsvSaturation),
                    Math.min(1, Theme.surface.hsvValue + 0.06),
                    GamemodeService.gamemodeActive ? 1.0 : Theme.panelOpacity)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation,
                                      Theme.text.hsvValue, 0.13)
                border.width: 1
                layer.enabled: true
                layer.effect: MultiEffect {
                    shadowEnabled:          true
                    shadowColor:            "#B0000000"
                    shadowBlur:             0.7
                    shadowVerticalOffset:   10
                    shadowHorizontalOffset: 0
                }
            }

            ColumnLayout {
                anchors { fill: parent; leftMargin: 16; rightMargin: 16; topMargin: 14; bottomMargin: 14 }
                spacing: 8

                // ── Encabezado ────────────────────────────────────────────────────
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Image {
                        width:      20; height: 20
                        source:     Theme.iconsPath + "wallpaper.svg"
                        sourceSize: Qt.size(20, 20)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization:      1.0
                            colorizationColor: Theme.text
                        }
                    }

                    Text {
                        text: wallpaperDir !== ""
                            ? I18n.t("wallpaper.title") + (wallpaperFiles.length > 0
                                ? "  ·  " + wallpaperFiles.length + " " + I18n.t("wallpaper.files_count")
                                : "  ·  " + I18n.t("common.actions.loading"))
                            : I18n.t("wallpaper.title")
                        color: Theme.text
                        font { pixelSize: 14; bold: true; family: Theme.fontFamily }
                        Layout.fillWidth: true
                    }

                    // Contador N / Total
                    Text {
                        visible: wallpaperFiles.length > 0 || recentWallpapers.length > 0
                        text:    (pickerCard.globalIndex + 1) + " / " + (wallpaperFiles.length + recentWallpapers.length)
                        color:   Theme.text
                        opacity: 0.45
                        font { pixelSize: 12; family: Theme.fontFamily }
                    }

                    // ── Botón de monitor objetivo ─────────────────────────────────
                    Rectangle {
                        id: monitorBtn
                        implicitHeight: 26
                        implicitWidth:  monitorBtnRow.implicitWidth + 16
                        radius: 6
                        color: monitorMenuOpen
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                            : monitorBtnHov.containsMouse
                              ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.09)
                              : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                        Behavior on color { ColorAnimation { duration: 100 } }

                        HoverHandler { id: monitorBtnHov }

                        RowLayout {
                            id: monitorBtnRow
                            anchors.centerIn: parent
                            spacing: 5

                            Text {
                                text:  root.selectedTargetMonitor === "all" ? I18n.t("config.wallpaper.all_monitors", "Todos") : root.selectedTargetMonitor
                                color: monitorMenuOpen ? Theme.accent : Theme.text
                                font { pixelSize: 11; family: Theme.fontFamily }
                                Behavior on color { ColorAnimation { duration: 100 } }
                            }
                            Text {
                                text:    monitorMenuOpen ? "▲" : "▼"
                                color:   monitorMenuOpen ? Theme.accent : Theme.text
                                opacity: 0.55
                                font { family: Theme.fontFamily; pixelSize: 8 }
                                Behavior on color { ColorAnimation { duration: 100 } }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape:  Qt.PointingHandCursor
                            onClicked: {
                                sortMenuOpen = false
                                transitionMenuOpen = false
                                monitorMenuOpen = !monitorMenuOpen
                            }
                        }
                    }

                    // ── Botón de ordenamiento ─────────────────────────────────────
                    Rectangle {
                        id: sortBtn
                        implicitHeight: 26
                        implicitWidth:  sortBtnRow.implicitWidth + 16
                        radius: 6
                        color: sortMenuOpen
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                            : sortBtnHov.containsMouse
                              ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.09)
                              : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                        Behavior on color { ColorAnimation { duration: 100 } }

                        HoverHandler { id: sortBtnHov }

                        RowLayout {
                            id: sortBtnRow
                            anchors.centerIn: parent
                            spacing: 5

                            Text {
                                text:  sortLabel()
                                color: sortMenuOpen ? Theme.accent : Theme.text
                                font { pixelSize: 11; family: Theme.fontFamily }
                                Behavior on color { ColorAnimation { duration: 100 } }
                            }
                            Text {
                                text:    sortMenuOpen ? "▲" : "▼"
                                color:   sortMenuOpen ? Theme.accent : Theme.text
                                opacity: 0.55
                                font { family: Theme.fontFamily; pixelSize: 8 }
                                Behavior on color { ColorAnimation { duration: 100 } }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape:  Qt.PointingHandCursor
                            onClicked: {
                                transitionMenuOpen = false
                                sortMenuOpen = !sortMenuOpen
                            }
                        }
                    }

                    // ── Botón de transición ───────────────────────────────────────
                    Rectangle {
                        id: transitionBtn
                        implicitHeight: 26
                        implicitWidth:  transitionBtnRow.implicitWidth + 16
                        radius: 6
                        color: transitionMenuOpen
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                            : transitionBtnHov.containsMouse
                              ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.09)
                              : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                        Behavior on color { ColorAnimation { duration: 100 } }

                        HoverHandler { id: transitionBtnHov }

                        RowLayout {
                            id: transitionBtnRow
                            anchors.centerIn: parent
                            spacing: 5

                            Text {
                                text:  transitionLabel()
                                color: transitionMenuOpen ? Theme.accent : Theme.text
                                font { pixelSize: 11; family: Theme.fontFamily }
                                Behavior on color { ColorAnimation { duration: 100 } }
                            }
                            Text {
                                text:    transitionMenuOpen ? "▲" : "▼"
                                color:   transitionMenuOpen ? Theme.accent : Theme.text
                                opacity: 0.55
                                font { family: Theme.fontFamily; pixelSize: 8 }
                                Behavior on color { ColorAnimation { duration: 100 } }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape:  Qt.PointingHandCursor
                            onClicked: {
                                sortMenuOpen = false
                                transitionMenuOpen = !transitionMenuOpen
                            }
                        }
                    }
                }

                // Separador
                Rectangle {
                    Layout.fillWidth:    true
                    height:              1
                    color:               Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                    Layout.bottomMargin: 2
                }

                // ── Carrusel ──────────────────────────────────────────────────────
                Item {
                    Layout.fillWidth:      true
                    Layout.preferredHeight: thumbH + 36

                    // Falta wallpaperDir en wallpaper.conf
                    Text {
                        visible:             wallpaperDir === ""
                        anchors.centerIn:    parent
                        text:                I18n.t("wallpaper.no_dir_warning")
                        color:               Theme.warning
                        horizontalAlignment: Text.AlignHCenter
                        font { pixelSize: 13; family: Theme.fontFamily }
                        lineHeight: 1.6
                    }

                    // Cargando
                    Text {
                        visible:          wallpaperDir !== "" && wallpaperFiles.length === 0
                        anchors.centerIn: parent
                        text:             I18n.t("wallpaper.loading")
                        color:            Theme.text
                        opacity:          0.5
                        font { pixelSize: 13; family: Theme.fontFamily }
                    }

                    // ── ListView unificado ────────────────────────────────────────
                    // Wrapper con clip + márgenes extra para que scale:1.1 no se recorte
                    Item {
                        id: listClipWrapper
                        anchors {
                            left: parent.left; leftMargin: 14
                            right: parent.right; rightMargin: 14
                            top: parent.top; topMargin: -10
                            bottom: parent.bottom; bottomMargin: -10
                        }
                        clip: true

                    ListView {
                        id: wallList
                        anchors {
                            left:   parent.left
                            right:  parent.right
                            top:    parent.top; topMargin: 10
                            bottom: parent.bottom; bottomMargin: 10
                        }
                        leftMargin: 8
                        rightMargin: 8
                        visible:      wallpaperDir !== ""

                        orientation:  ListView.Horizontal
                        model:        wallpaperFiles
                        currentIndex: 0
                        spacing:      cardSpacing
                        clip:         false
                        focus:        true
                        interactive:  false
                        cacheBuffer:  thumbW * 2

                        Keys.onLeftPressed:  if (pickerCard.globalIndex > 0) pickerCard.globalIndex--
                        Keys.onRightPressed: if (pickerCard.globalIndex < recentWallpapers.length + wallpaperFiles.length - 1) pickerCard.globalIndex++
                        Keys.onReturnPressed: applySelected()
                        Keys.onEnterPressed:  applySelected()

                        function applySelected() {
                            var gi = pickerCard.globalIndex
                            if (gi < recentWallpapers.length) {
                                applyWallpaper(recentWallpapers[gi])
                            } else {
                                var wi = gi - recentWallpapers.length
                                if (wi >= 0 && wi < wallpaperFiles.length)
                                    applyWallpaper(wallpaperFiles[wi])
                            }
                        }

                        header: Row {
                            spacing: cardSpacing
                            visible: recentWallpapers.length > 0
                            Repeater {
                                model: recentWallpapers
                                delegate: Item {
                                    width:  thumbW + 16
                                    height: thumbH + 36

                                    required property string modelData
                                    required property int    index

                                    readonly property bool isCurrent: pickerCard.globalIndex === index
                                    readonly property string fileName: {
                                        var parts = modelData.split("/")
                                        return parts[parts.length - 1]
                                    }
                                    Rectangle {
                                        anchors.centerIn: parent
                                        anchors.verticalCenterOffset: -6
                                        width: thumbW; height: thumbH
                                        radius:       10
                                        scale:        isCurrent ? 1.1 : 1.0
                                        z:            isCurrent ? 10 : 0
                                        color: isCurrent
                                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                                            : rHov.containsMouse
                                              ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                              : "transparent"
                                        border.color: isCurrent ? Theme.accent : "transparent"
                                        border.width: 2
                                        Behavior on color        { ColorAnimation { duration: 130 } }
                                        Behavior on border.color { ColorAnimation { duration: 130 } }
                                        Behavior on scale        { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }

                                        HoverHandler { id: rHov }

                                        ColumnLayout {
                                            anchors { fill: parent; margins: 6 }
                                            spacing: 5
                                            ClippingRectangle {
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                radius: 7
                                                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue * 0.75, 1)
                                                clip: true

                                                Image {
                                                    id: rThumb
                                                    anchors.fill: parent
                                                    source: root._showThumbs ? "file://" + modelData : ""
                                                    fillMode: Image.PreserveAspectCrop
                                                    asynchronous: true
                                                    smooth: true
                                                    mipmap: false
                                                    sourceSize: Qt.size(thumbW, thumbH)
                                                }

                                                Rectangle {
                                                    anchors.fill: parent
                                                    radius: 7
                                                    color: isCurrent ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                                                    Behavior on color { ColorAnimation { duration: 130 } }
                                                }

                                                Item {
                                                    anchors.fill: parent
                                                    visible: !root._showThumbs || rThumb.status !== Image.Ready
                                                    Image {
                                                        anchors.centerIn: parent
                                                        sourceSize.width: 18; sourceSize.height: 18
                                                        opacity: 0.5
                                                        source: !root._showThumbs ? Theme.iconsPath + "image.svg"
                                                              : rThumb.status === Image.Loading ? Theme.iconsPath + "loading.svg"
                                                              : Theme.iconsPath + "error.svg"
                                                        layer.enabled: true
                                                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                                                    }
                                                }
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: fileName
                                                color: isCurrent ? Theme.accent : Theme.muted
                                                font { pixelSize: 11; family: Theme.fontFamily; bold: isCurrent }
                                                Behavior on color { ColorAnimation { duration: 130 } }
                                                elide: Text.ElideRight
                                                horizontalAlignment: Text.AlignHCenter
                                            }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                pickerCard.globalIndex = index
                                                wallList.forceActiveFocus()
                                            }
                                            onDoubleClicked: {
                                                pickerCard.globalIndex = index
                                                wallList.applySelected()
                                            }
                                        }
                                    }
                                }
                            }

                            // Separador Vertical
                            Item {
                                width: 1 + cardSpacing
                                height: thumbH + 36
                                Rectangle {
                                    anchors.centerIn: parent
                                    height: parent.height - 24
                                    width: 1
                                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                                }
                            }
                        }

                        // ── Delegate: una card por wallpaper ──────────────────────
                        delegate: Item {
                            width:  thumbW + 16
                            height: thumbH + 36

                            required property string modelData
                            required property int    index

                            readonly property bool   isCurrent: pickerCard.globalIndex === (recentWallpapers.length + index)
                            readonly property string fileName: {
                                var parts = modelData.split("/")
                                return parts[parts.length - 1]
                            }
                            Rectangle {
                                anchors.centerIn: parent
                                anchors.verticalCenterOffset: -6
                                width: thumbW; height: thumbH
                                radius:       10
                                scale:        isCurrent ? 1.1 : 1.0
                                z:            isCurrent ? 10 : 0
                                color: isCurrent
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                                    : cardHov.containsMouse
                                      ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                      : "transparent"
                                border.color: isCurrent ? Theme.accent : "transparent"
                                border.width: 2
                                Behavior on color        { ColorAnimation { duration: 130 } }
                                Behavior on border.color { ColorAnimation { duration: 130 } }
                                Behavior on scale        { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }

                                HoverHandler { id: cardHov }

                                ColumnLayout {
                                    anchors { fill: parent; margins: 7 }
                                    spacing: 6

                                    ClippingRectangle {
                                        Layout.fillWidth:  true
                                        Layout.fillHeight: true
                                        radius: 7
                                        color:  Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue * 0.75, 1)
                                        clip: true

                                        Image {
                                            id:           thumb
                                            anchors.fill: parent
                                            source:       root._showThumbs ? "file://" + modelData : ""
                                            fillMode:     Image.PreserveAspectCrop
                                            asynchronous: true
                                            smooth:       true
                                            mipmap:       false
                                            sourceSize: Qt.size(thumbW, thumbH)
                                        }

                                        Rectangle {
                                            anchors.fill: parent
                                            radius:       7
                                            color: isCurrent ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                                            Behavior on color { ColorAnimation { duration: 130 } }
                                        }

                                        Item {
                                            anchors.fill: parent
                                            visible:      thumb.status !== Image.Ready
                                            Image {
                                                anchors.centerIn: parent
                                                sourceSize.width:  22; sourceSize.height: 22
                                                opacity: 0.6
                                                source: thumb.status === Image.Loading ? Theme.iconsPath + "loading.svg" : thumb.status === Image.Error ? Theme.iconsPath + "error.svg" : Theme.iconsPath + "image.svg"
                                                layer.enabled: true
                                                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                                            }
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth:    true
                                        text:                fileName
                                        color:               isCurrent ? Theme.accent : Theme.muted
                                        font { pixelSize: 11; family: Theme.fontFamily; bold: isCurrent }
                                        elide:               Text.ElideRight
                                        horizontalAlignment: Text.AlignHCenter
                                        Behavior on color { ColorAnimation { duration: 130 } }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape:  Qt.PointingHandCursor
                                    onClicked: {
                                        pickerCard.globalIndex = recentWallpapers.length + index
                                        wallList.forceActiveFocus()
                                    }
                                    onDoubleClicked: {
                                        pickerCard.globalIndex = recentWallpapers.length + index
                                        wallList.applySelected()
                                    }
                                }
                            }
                        }
                    }
                    } // listClipWrapper

                    // ── Scroll con rueda (sobre todo el carrusel) ─────────────
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.NoButton
                        onWheel: wheel => {
                            var dx = wheel.angleDelta.x
                            var dy = wheel.angleDelta.y
                            var goNext = Math.abs(dx) > Math.abs(dy) ? dx < 0 : dy < 0
                            if (goNext) {
                                if (pickerCard.globalIndex < recentWallpapers.length + wallpaperFiles.length - 1)
                                    pickerCard.globalIndex++
                            } else {
                                if (pickerCard.globalIndex > 0)
                                    pickerCard.globalIndex--
                            }
                            wallList.forceActiveFocus()
                            wheel.accepted = true
                        }
                    }


                }

                // ── Hint ──────────────────────────────────────────────────────────
                // Text {
                //     text:    "← →  /  scroll   navegar  ·  Enter   aplicar  ·  Esc   cerrar"
                //     color:   Theme.text
                //     opacity: 0.32
                //     font { pixelSize: 11; family: Theme.fontFamily }
                //     Layout.alignment: Qt.AlignHCenter
                // }
            }

            // ── Menú desplegable de monitores ─────────────────────────────────────
            Rectangle {
                id: monitorDropdown
                visible: monitorMenuOpen
                z: 20
                anchors {
                    top:         parent.top
                    topMargin:   54
                    right:       parent.right
                    rightMargin: 16 + transitionBtn.width + 8 + sortBtn.width + 8
                }
                width:  220
                height: monitorOptCol.implicitHeight + 16
                radius: 10
                color: Qt.hsva(
                    Theme.surface.hsvHue,
                    Math.min(1, Theme.surface.hsvSaturation),
                    Math.min(1, Theme.surface.hsvValue + 0.13),
                    0.98)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.13)
                border.width: 1

                ColumnLayout {
                    id: monitorOptCol
                    anchors { top: parent.top; left: parent.left; right: parent.right; margins: 8 }
                    spacing: 2

                    // Opción: Todos los monitores
                    Rectangle {
                        id: allMonOption
                        readonly property bool isSelected: root.selectedTargetMonitor === "all"

                        Layout.fillWidth: true
                        implicitHeight:   30
                        radius: 6
                        color: allMonOption.isSelected
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                            : allMonHov.containsMouse
                              ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                              : "transparent"
                        Behavior on color { ColorAnimation { duration: 100 } }

                        HoverHandler { id: allMonHov }

                        RowLayout {
                            anchors { fill: parent; leftMargin: 10; rightMargin: 8 }
                            spacing: 8

                            Rectangle {
                                width: 6; height: 6; radius: 3
                                color: allMonOption.isSelected ? Theme.accent : "transparent"
                                border.color: allMonOption.isSelected ? "transparent"
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.25)
                                border.width: 1
                            }

                            Text {
                                text:  I18n.t("config.wallpaper.all_monitors", "Todos los monitores")
                                color: allMonOption.isSelected ? Theme.accent : Theme.text
                                font { pixelSize: 12; family: Theme.fontFamily; bold: allMonOption.isSelected }
                                Layout.fillWidth: true
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape:  Qt.PointingHandCursor
                            onClicked: {
                                root.selectedTargetMonitor = "all"
                                root.monitorMenuOpen = false
                            }
                        }
                    }

                    // Opciones por cada monitor conectado
                    Repeater {
                        model: Quickshell.screens || []

                        delegate: Rectangle {
                            id: monOption
                            required property var modelData
                            readonly property bool isSelected: modelData.name === root.selectedTargetMonitor

                            Layout.fillWidth: true
                            implicitHeight:   30
                            radius: 6
                            color: monOption.isSelected
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                                : itemMonHov.containsMouse
                                  ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                  : "transparent"
                            Behavior on color { ColorAnimation { duration: 100 } }

                            HoverHandler { id: itemMonHov }

                            RowLayout {
                                anchors { fill: parent; leftMargin: 10; rightMargin: 8 }
                                spacing: 8

                            Rectangle {
                                width: 6; height: 6; radius: 3
                                color: monOption.isSelected ? Theme.accent : "transparent"
                                border.color: monOption.isSelected ? "transparent"
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.25)
                                border.width: 1
                            }

                            Text {
                                text:  modelData.name + (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name === modelData.name ? " (" + I18n.t("config.displays.focused", "enfocada") + ")" : "")
                                color: monOption.isSelected ? Theme.accent : Theme.text
                                font { pixelSize: 12; family: Theme.fontFamily; bold: monOption.isSelected }
                                Layout.fillWidth: true
                            }
                        }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape:  Qt.PointingHandCursor
                                onClicked: {
                                    root.selectedTargetMonitor = modelData.name
                                    root.monitorMenuOpen = false
                                }
                            }
                        }
                    }
                }
            }

            // ── Menú desplegable de orden ─────────────────────────────────────────
            Rectangle {
                id: sortDropdown
                visible: sortMenuOpen
                z: 20
                anchors {
                    top:         parent.top
                    topMargin:   54
                    right:       parent.right
                    rightMargin: 16 + transitionBtn.width + 8
                }
                width:  220
                height: sortOptCol.implicitHeight + 16
                radius: 10
                color: Qt.hsva(
                    Theme.surface.hsvHue,
                    Math.min(1, Theme.surface.hsvSaturation),
                    Math.min(1, Theme.surface.hsvValue + 0.13),
                    0.98)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.13)
                border.width: 1

                ColumnLayout {
                    id: sortOptCol
                    anchors { top: parent.top; left: parent.left; right: parent.right; margins: 8 }
                    spacing: 2

                    Repeater {
                        model: sortOptions

                        delegate: Rectangle {
                            required property var modelData
                            required property int index

                            readonly property bool isSelected: modelData.id === currentSort

                            Layout.fillWidth: true
                            implicitHeight:   30
                            radius: 6
                            color: isSelected
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                                : optHov.containsMouse
                                  ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                  : "transparent"
                            Behavior on color { ColorAnimation { duration: 100 } }

                            HoverHandler { id: optHov }

                            RowLayout {
                                anchors { fill: parent; leftMargin: 10; rightMargin: 8 }
                                spacing: 8

                                Rectangle {
                                    width: 6; height: 6; radius: 3
                                    color:        isSelected ? Theme.accent : "transparent"
                                    border.color: isSelected ? "transparent"
                                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.25)
                                    border.width: 1
                                }

                                Text {
                                    text:  I18n.t(modelData.labelKey)
                                    color: isSelected ? Theme.accent : Theme.text
                                    font { pixelSize: 12; family: Theme.fontFamily; bold: isSelected }
                                    Layout.fillWidth: true
                                    Behavior on color { ColorAnimation { duration: 100 } }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape:  Qt.PointingHandCursor
                                onClicked:    changeSort(modelData.id)
                            }
                        }
                    }
                }
            }

            // ── Menú desplegable de transiciones ──────────────────────────────────
            Rectangle {
                id: transitionDropdown
                visible: transitionMenuOpen
                z: 20
                anchors {
                    top:         parent.top
                    topMargin:   54
                    right:       parent.right
                    rightMargin: 16
                }
                width:  220
                height: transitionOptCol.implicitHeight + 16
                radius: 10
                color: Qt.hsva(
                    Theme.surface.hsvHue,
                    Math.min(1, Theme.surface.hsvSaturation),
                    Math.min(1, Theme.surface.hsvValue + 0.13),
                    0.98)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.13)
                border.width: 1

                ColumnLayout {
                    id: transitionOptCol
                    anchors { top: parent.top; left: parent.left; right: parent.right; margins: 8 }
                    spacing: 2

                    Repeater {
                        model: transitionOptions

                        delegate: Rectangle {
                            required property var modelData
                            required property int index

                            readonly property bool isSelected: modelData.id === currentTransition

                            Layout.fillWidth: true
                            implicitHeight:   30
                            radius: 6
                            color: isSelected
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                                : optHov.containsMouse
                                  ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                  : "transparent"
                            Behavior on color { ColorAnimation { duration: 100 } }

                            HoverHandler { id: optHov }

                            RowLayout {
                                anchors { fill: parent; leftMargin: 10; rightMargin: 8 }
                                spacing: 8

                                Rectangle {
                                    width: 6; height: 6; radius: 3
                                    color:        isSelected ? Theme.accent : "transparent"
                                    border.color: isSelected ? "transparent"
                                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.25)
                                    border.width: 1
                                }

                                Text {
                                    text:  I18n.t(modelData.labelKey)
                                    color: isSelected ? Theme.accent : Theme.text
                                    font { pixelSize: 12; family: Theme.fontFamily; bold: isSelected }
                                    Layout.fillWidth: true
                                    Behavior on color { ColorAnimation { duration: 100 } }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape:  Qt.PointingHandCursor
                                onClicked:    changeTransition(modelData.id)
                            }
                        }
                    }
                }
            }

            // ── Overlay "Aplicando…" ──────────────────────────────────────────────
            Rectangle {
                id:           applyOverlay
                anchors.fill: parent
                visible:      false
                z:            30
                radius:       18
                color: Qt.hsva(
                    Theme.surface.hsvHue,
                    Math.min(1, Theme.surface.hsvSaturation),
                    Math.min(1, Theme.surface.hsvValue + 0.04),
                    0.95)

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 12

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        width: 40; height: 80
                        color: "transparent"

                        Image {
                            anchors.centerIn: parent
                            width: 40; height: 40
                            source:     Theme.iconsPath + "refresh.svg"
                            sourceSize: Qt.size(40, 40)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization:      1.0
                                colorizationColor: Theme.accent
                            }
                        }

                        NumberAnimation on rotation {
                            from: 0; to: 360; duration: 900
                            loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                            running: applyOverlay.visible
                            easing.type: Easing.Linear
                        }
                    }

                    Text {
                        text: I18n.t("wallpaper.applying")
                        color: Theme.text
                        font { pixelSize: 15; bold: true; family: Theme.fontFamily }
                        Layout.alignment: Qt.AlignHCenter
                    }

                    Text {
                        text: wallpaperProc.targetPath !== ""
                            ? wallpaperProc.targetPath.split("/").pop() : ""
                        color:   Theme.accent
                        opacity: 0.75
                        font { pixelSize: 12; family: Theme.fontFamily }
                        Layout.alignment: Qt.AlignHCenter
                    }
                }
            }
        }
    }
}
