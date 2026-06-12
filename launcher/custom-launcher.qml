// ─────────────────────────────────────────────────────────────────────────────
// custom-launcher.qml ─── Lanzador genérico tipo rofi -dmenu para Quickshell
//
// REQUISITOS:
//   - Quickshell con soporte Wayland (wlr-layer-shell)
//   - Íconos: send.svg en ~/.config/quickshell/icons/
//   - Theme.qml en el mismo directorio
//
// USO (ejemplo con cliphist):
//   CUSTOM_LIST_CMD="cliphist list" \
//   CUSTOM_EXEC_CMD="cliphist decode | wl-copy" \
//   CUSTOM_PLACEHOLDER="Selecciona una entrada del portapapeles..." \
//   qs -p ~/.config/quickshell/launcher/custom-launcher.qml
//
// VARIABLES DE ENTORNO (todas opcionales salvo CUSTOM_LIST_CMD/CUSTOM_EXEC_CMD):
//
// ── Básicas ─────────────────────────────────────────────────────────────────
//   CUSTOM_LIST_CMD         Comando que genera la lista (una línea por ítem)
//   CUSTOM_EXEC_CMD         Comando que recibe el ítem (stdin en s/i/d, $N en f)
//   CUSTOM_PLACEHOLDER      Texto del placeholder
//   CUSTOM_ICON             Nombre del SVG en Theme.iconsPath
//   CUSTOM_FORMAT           Formato de salida (default: "s"):
//                             s → texto del ítem
//                             i → índice 0-based
//                             d → índice 1-based
//                             f / fN → texto del input como $N (default $1)
//                             q → como s, comillas dobles escapadas
//                             e → como s, single-quoted shell-escape
//
// ── Fase 1: básicas ─────────────────────────────────────────────────────────
//   CUSTOM_LINES            Filas visibles antes de scroll (default 8)
//   CUSTOM_INITIAL_QUERY    Pre-filtro al abrir (rofi -filter)
//   CUSTOM_PASSWORD         1/true → muestra • en lugar del texto
//   CUSTOM_MESG             Mensaje secundario debajo del input
//   CUSTOM_NO_MATCH_EXEC    1/true → Enter sin match envía el texto literal
//   CUSTOM_DISPLAY_SEP      Separador display|||value (default "|||")
//   CUSTOM_SEP              Separador entre ítems en LIST_CMD (default "\n",
//                            soporta "\0" / "NUL")
//   CUSTOM_AUTO_SELECT      1/true → ejecutar si queda 1 solo ítem
//
// ── Fase 2: filtrado avanzado ───────────────────────────────────────────────
//   CUSTOM_DEBOUNCE_MS      Debounce del filtro en ms (default 0)
//   CUSTOM_EXEC_SEARCH_CMD  Búsqueda dinámica: query como $1, stdout = lista
//   CUSTOM_TOKENIZE         1/true → dividir query por espacios (AND tokens)
//   CUSTOM_MATCH            substring (default) | prefix | fuzzy
//
// ── Fase 3: multi-select, keybinds, íconos ──────────────────────────────────
//   CUSTOM_MULTI_SELECT     1/true → Tab marca, Enter envía todos
//   CUSTOM_OUTPUT_SEP       Separador en salida multi-select (default "\n")
//   CUSTOM_KEY_CUSTOM_1..9  Comandos para Ctrl+1..Ctrl+9
//   CUSTOM_ICONS_IN_ROWS    1/true → línea = icon|||display|||value
//   CUSTOM_IMAGES_IN_ROWS   1/true → línea = imgPath[|||display[|||value]] (thumbs grandes)
//
// ── Fase 4: cosmética / posición ────────────────────────────────────────────
//   CUSTOM_WIDTH            Ancho de la píldora en px (default 560)
//   CUSTOM_ANCHOR           top | center (default) | bottom
//   CUSTOM_MARGIN_TOP       Margen superior si anchor=top (default 80)
//   CUSTOM_MARGIN_BOTTOM    Margen inferior si anchor=bottom (default 80)
//   CUSTOM_MARKUP           1/true → mesg y filas con HTML/RichText
//
// CONTROLES:
//   Escribir              Filtrar / query
//   ↑ / ↓  o  Scroll      Navegar resultados
//   Enter / send          Ejecutar
//   Tab                   Marcar/desmarcar (multi-select)
//   Ctrl+1..9             Ejecutar keybind alternativo
//   Escape / clic fuera   Cerrar
// ─────────────────────────────────────────────────────────────────────────────

import "."
import quickshell 1.0
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick.Controls
import QtQuick.Effects

ShellRoot {
    id: root

    // ── Instancia única ───────────────────────────────────────────────────────
    readonly property string _xdgDir: Quickshell.env("XDG_RUNTIME_DIR") || "/dev/shm"
    readonly property string lockFile:      _xdgDir + "/qs-custom-launcher.lock"
    readonly property string otherLockFile: _xdgDir + "/qs-app-launcher.lock"

    // ── Estado global ─────────────────────────────────────────────────────────
    property var    allItems:      []
    property var    filteredItems: []
    property int    selectedIndex: 0
    property string placeholder:   "Selecciona una opción..."
    property string customIcon:    ""
    property string customFormat:  "s"
    property int    argPosition:   1

    // Fase 1
    property int    customLines:    8
    property string initialQuery:   ""
    property bool   passwordMode:   false
    property string mesgText:       ""
    property bool   noMatchExec:    false
    property string displaySep:     "|||"
    property string itemSep:        "\n"
    property bool   autoSelect:     false
    property bool   listLoadComplete: false

    // Fase 2
    property int    debounceMs:     0
    property string execSearchCmd:  ""
    property bool   tokenize:       false
    property string matchMode:      "substring"

    // Fase 3
    property bool   multiSelect:    false
    property string outputSep:      "\n"
    property var    selectedValues: []
    property var    keyCustom:      ({})
    property bool   iconsInRows:    false
    property bool   imagesInRows:   false   // CUSTOM_IMAGES_IN_ROWS=1 → thumbnails grandes con aspect ratio

    // Fase 4
    property int    customWidth:    560
    property string customAnchor:   "center"
    property int    marginTop:      80
    property int    marginBottom:   80
    property bool   customMarkup:   false

    // ── Helpers ──────────────────────────────────────────────────────────────
    function envBool(s) {
        if (!s) return false
        var v = String(s).trim().toLowerCase()
        return v === "1" || v === "true" || v === "yes" || v === "on"
    }

    function parseLine(line) {
        var parts = displaySep !== "" ? line.split(displaySep) : [line]
        var icon = "", display, value, imgPath = "", isImage = false
        if (imagesInRows) {
            // Formatos: <imgPath> | <imgPath>|||<display> | <imgPath>|||<display>|||<value>
            imgPath = parts[0]
            isImage = imgPath !== ""
            if (parts.length >= 2 && parts[1] !== "") {
                display = parts[1]
            } else {
                // Default: basename del path
                var slash = imgPath.lastIndexOf("/")
                display = slash >= 0 ? imgPath.substring(slash + 1) : imgPath
            }
            value = parts.length >= 3 ? parts.slice(2).join(displaySep) : imgPath
        } else if (iconsInRows) {
            if (parts.length >= 3) {
                icon = parts[0]
                display = parts[1]
                value = parts.slice(2).join(displaySep)
            } else if (parts.length === 2) {
                icon = parts[0]
                display = parts[1]
                value = parts[1]
            } else {
                display = parts[0]
                value = parts[0]
            }
        } else {
            display = parts[0]
            value = parts.length > 1 ? parts.slice(1).join(displaySep) : display
        }
        return { icon: icon, display: display, value: value, isImage: isImage, imgPath: imgPath }
    }

    // Líneas crudas para poder reparsear si las flags llegan tarde (race con env readers)
    property var _rawLines: []

    function pushItem(line) {
        if (line === "") return
        _rawLines.push(line)
        var it = parseLine(line)
        allItems.push(it)
        allItemsChanged()
        filteredItems = allItems.slice()
        filteredItemsChanged()
    }

    function reparseAll() {
        var newItems = []
        for (var i = 0; i < _rawLines.length; i++) {
            newItems.push(parseLine(_rawLines[i]))
        }
        allItems = newItems
        allItemsChanged()
        filteredItems = allItems.slice()
        filteredItemsChanged()
    }

    onImagesInRowsChanged: reparseAll()
    onIconsInRowsChanged:  reparseAll()
    onDisplaySepChanged:   reparseAll()

    // ── Lectores de env ──────────────────────────────────────────────────────
    Process {
        id: placeholderProc
        command: ["/bin/sh", "-c", "p=\"$CUSTOM_PLACEHOLDER\"; [ -n \"$p\" ] && printf '%s' \"$p\" || printf '%s' 'Selecciona una opción...'"]
        running: true
        stdout: SplitParser { onRead: line => { if (line.trim() !== "") placeholder = line.trim() } }
    }

    Process {
        id: iconProc
        command: ["/bin/sh", "-c", "i=\"$CUSTOM_ICON\"; [ -n \"$i\" ] && printf '%s' \"$i\""]
        running: true
        stdout: SplitParser { onRead: line => { if (line.trim() !== "") customIcon = line.trim() } }
    }

    Process {
        id: formatProc
        command: ["/bin/sh", "-c", "f=\"$CUSTOM_FORMAT\"; [ -n \"$f\" ] && printf '%s' \"$f\" || printf 's'"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                var raw = line.trim()
                if (raw === "") return
                if (raw.charAt(0) === "f") {
                    customFormat = "f"
                    selectedIndex = -1
                    var numStr = raw.substring(1)
                    var num = numStr === "" ? 1 : parseInt(numStr, 10)
                    argPosition = (isNaN(num) || num < 1) ? 1 : num
                } else {
                    customFormat = raw
                }
            }
        }
    }

    Process {
        id: linesProc
        command: ["/bin/sh", "-c", "printf '%s' \"$CUSTOM_LINES\""]
        running: true
        stdout: SplitParser {
            onRead: line => {
                var n = parseInt(line.trim(), 10)
                if (!isNaN(n) && n >= 1) customLines = n
            }
        }
    }

    Process {
        id: initialQueryProc
        command: ["/bin/sh", "-c", "printf '%s' \"$CUSTOM_INITIAL_QUERY\""]
        running: true
        stdout: SplitParser { onRead: line => { if (line !== "") initialQuery = line } }
    }

    Process {
        id: passwordProc
        command: ["/bin/sh", "-c", "printf '%s' \"$CUSTOM_PASSWORD\""]
        running: true
        stdout: SplitParser { onRead: line => { passwordMode = envBool(line) } }
    }

    Process {
        id: mesgProc
        command: ["/bin/sh", "-c", "printf '%s' \"$CUSTOM_MESG\""]
        running: true
        stdout: SplitParser { onRead: line => { mesgText = line } }
    }

    Process {
        id: noMatchProc
        command: ["/bin/sh", "-c", "printf '%s' \"$CUSTOM_NO_MATCH_EXEC\""]
        running: true
        stdout: SplitParser { onRead: line => { noMatchExec = envBool(line) } }
    }

    Process {
        id: displaySepProc
        command: ["/bin/sh", "-c", "v=\"$CUSTOM_DISPLAY_SEP\"; [ -n \"$v\" ] && printf '%s' \"$v\" || printf '%s' '|||'"]
        running: true
        stdout: SplitParser { onRead: line => { displaySep = line } }
    }

    Process {
        id: itemSepProc
        command: ["/bin/sh", "-c", "printf '%s' \"$CUSTOM_SEP\""]
        running: true
        stdout: SplitParser {
            onRead: line => {
                var v = line
                if (v === "" ) return
                if (v === "\\0" || v.toUpperCase() === "NUL") v = "\0"
                itemSep = v
            }
        }
    }

    Process {
        id: autoSelectProc
        command: ["/bin/sh", "-c", "printf '%s' \"$CUSTOM_AUTO_SELECT\""]
        running: true
        stdout: SplitParser { onRead: line => { autoSelect = envBool(line) } }
    }

    Process {
        id: debounceProc
        command: ["/bin/sh", "-c", "printf '%s' \"$CUSTOM_DEBOUNCE_MS\""]
        running: true
        stdout: SplitParser {
            onRead: line => {
                var n = parseInt(line.trim(), 10)
                if (!isNaN(n) && n >= 0) debounceMs = n
            }
        }
    }

    Process {
        id: execSearchProc
        command: ["/bin/sh", "-c", "printf '%s' \"$CUSTOM_EXEC_SEARCH_CMD\""]
        running: true
        stdout: SplitParser { onRead: line => { execSearchCmd = line } }
        onRunningChanged: {
            if (!running && execSearchCmd !== "") {
                listProc.running = false
                filterItems("")
            }
        }
    }

    Process {
        id: tokenizeProc
        command: ["/bin/sh", "-c", "printf '%s' \"$CUSTOM_TOKENIZE\""]
        running: true
        stdout: SplitParser { onRead: line => { tokenize = envBool(line) } }
    }

    Process {
        id: matchModeProc
        command: ["/bin/sh", "-c", "printf '%s' \"$CUSTOM_MATCH\""]
        running: true
        stdout: SplitParser {
            onRead: line => {
                var v = line.trim().toLowerCase()
                if (v === "substring" || v === "prefix" || v === "fuzzy") matchMode = v
            }
        }
    }

    Process {
        id: multiSelectProc
        command: ["/bin/sh", "-c", "printf '%s' \"$CUSTOM_MULTI_SELECT\""]
        running: true
        stdout: SplitParser { onRead: line => { multiSelect = envBool(line) } }
    }

    Process {
        id: outputSepProc
        command: ["/bin/sh", "-c", "v=\"$CUSTOM_OUTPUT_SEP\"; [ -n \"$v\" ] && printf '%s' \"$v\" || printf '\\n'"]
        running: true
        stdout: SplitParser { onRead: line => { if (line !== "") outputSep = line } }
    }

    Process {
        id: keyCustomProc
        command: ["/bin/sh", "-c",
            "for n in 1 2 3 4 5 6 7 8 9; do v=$(eval \"printf '%s' \\\"\\$CUSTOM_KEY_CUSTOM_$n\\\"\"); " +
            "[ -n \"$v\" ] && printf '%s\\t%s\\n' \"$n\" \"$v\"; done"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                var idx = line.indexOf("\t")
                if (idx <= 0) return
                var n = parseInt(line.substring(0, idx), 10)
                var cmd = line.substring(idx + 1)
                if (!isNaN(n) && n >= 1 && n <= 9 && cmd !== "") {
                    var copy = Object.assign({}, keyCustom)
                    copy[n] = cmd
                    keyCustom = copy
                }
            }
        }
    }

    Process {
        id: iconsRowsProc
        command: ["/bin/sh", "-c", "printf '%s' \"$CUSTOM_ICONS_IN_ROWS\""]
        running: true
        stdout: SplitParser { onRead: line => { iconsInRows = envBool(line) } }
    }

    Process {
        id: imagesRowsProc
        command: ["/bin/sh", "-c", "printf '%s' \"$CUSTOM_IMAGES_IN_ROWS\""]
        running: true
        stdout: SplitParser { onRead: line => { imagesInRows = envBool(line) } }
    }

    Process {
        id: widthProc
        command: ["/bin/sh", "-c", "printf '%s' \"$CUSTOM_WIDTH\""]
        running: true
        stdout: SplitParser {
            onRead: line => {
                var n = parseInt(line.trim(), 10)
                if (!isNaN(n) && n >= 100) customWidth = n
            }
        }
    }

    Process {
        id: anchorProc
        command: ["/bin/sh", "-c", "printf '%s' \"$CUSTOM_ANCHOR\""]
        running: true
        stdout: SplitParser {
            onRead: line => {
                var v = line.trim().toLowerCase()
                if (v === "top" || v === "center" || v === "bottom") customAnchor = v
            }
        }
    }

    Process {
        id: marginTopProc
        command: ["/bin/sh", "-c", "printf '%s' \"$CUSTOM_MARGIN_TOP\""]
        running: true
        stdout: SplitParser {
            onRead: line => {
                var n = parseInt(line.trim(), 10)
                if (!isNaN(n) && n >= 0) marginTop = n
            }
        }
    }

    Process {
        id: marginBottomProc
        command: ["/bin/sh", "-c", "printf '%s' \"$CUSTOM_MARGIN_BOTTOM\""]
        running: true
        stdout: SplitParser {
            onRead: line => {
                var n = parseInt(line.trim(), 10)
                if (!isNaN(n) && n >= 0) marginBottom = n
            }
        }
    }

    Process {
        id: markupProc
        command: ["/bin/sh", "-c", "printf '%s' \"$CUSTOM_MARKUP\""]
        running: true
        stdout: SplitParser { onRead: line => { customMarkup = envBool(line) } }
    }

    // ── Apariencia: leer applauncher.conf directamente ────────────────────────
    // Este ShellRoot corre como proceso aparte de la shell principal, por lo que
    // la instancia local de AppService puede no tener su FileView listo cuando se
    // evalúa el binding del card. Leemos el .conf una vez con watchChanges=true
    // para tener el control total sin depender del singleton.
    property string _bgColorMode: "surface"
    property real   _bgOpacity:   0.75

    FileView {
        id: _appConf
        path: (Quickshell.env("HOME") || "") + "/.config/quickshell/config/applauncher.conf"
        preload: true
        watchChanges: true
        printErrors: false
        onLoaded: {
            var lines = (text() || "").split("\n")
            for (var i = 0; i < lines.length; i++) {
                var line = lines[i].trim()
                if (line === "" || line.charAt(0) === "#") continue
                var eq = line.indexOf("=")
                if (eq < 0) continue
                var k = line.substring(0, eq).trim()
                var v = line.substring(eq + 1).trim()
                if (k === "bgColorMode") {
                    _bgColorMode = v
                } else if (k === "bgOpacity") {
                    var n = parseFloat(v)
                    if (!isNaN(n)) _bgOpacity = n
                }
            }
        }
        onFileChanged: reload()
    }

    // ── Cargar lista desde CUSTOM_LIST_CMD (modo estático) ────────────────────
    Process {
        id: listProc
        command: ["/bin/sh", "-c",
            "_f=$(mktemp /tmp/qs-list-XXXXXX.sh); " +
            "printf '%s' \"$CUSTOM_LIST_CMD\" > \"$_f\"; sh \"$_f\"; rm -f \"$_f\""]
        running: true
        stdout: SplitParser {
            splitMarker: itemSep
            onRead: line => pushItem(line)
        }
        onRunningChanged: {
            if (!running) {
                listLoadComplete = true
                if (autoSelect && filteredItems.length === 1 && customFormat !== "f") {
                    selectedIndex = 0
                    Qt.callLater(launchSelected)
                }
            }
        }
    }

    // ── Búsqueda dinámica (modo exec-search) ─────────────────────────────────
    Process {
        id: searchProc
        running: false
        stdout: SplitParser {
            splitMarker: itemSep
            onRead: line => pushItem(line)
        }
    }

    // ── Debounce timer ───────────────────────────────────────────────────────
    Timer {
        id: filterDebounce
        repeat: false
        onTriggered: filterItems(searchInput.text)
    }

    // ── Lógica de matching ───────────────────────────────────────────────────
    function fuzzyMatch(needle, hay) {
        var i = 0, j = 0
        while (i < needle.length && j < hay.length) {
            if (needle.charAt(i) === hay.charAt(j)) i++
            j++
        }
        return i === needle.length
    }

    function tokenMatches(token, hay) {
        if (matchMode === "prefix") return hay.indexOf(token) === 0
        if (matchMode === "fuzzy")  return fuzzyMatch(token, hay)
        return hay.indexOf(token) !== -1
    }

    function itemMatches(item, tokens) {
        var hay = (item.display || "").toLowerCase()
        for (var t = 0; t < tokens.length; t++) {
            if (!tokenMatches(tokens[t], hay)) return false
        }
        return true
    }

    // ── Filtrar ítems ────────────────────────────────────────────────────────
    function filterItems(query) {
        // Modo exec-search: relanzar proceso con query como $1
        if (execSearchCmd !== "") {
            if (searchProc.running) searchProc.running = false
            allItems = []
            filteredItems = []
            allItemsChanged()
            filteredItemsChanged()
            searchProc.command = ["/bin/sh", "-c", "eval \"$CUSTOM_EXEC_SEARCH_CMD\"", "sh", query]
            searchProc.running = true
            selectedIndex = customFormat === "f" ? -1 : 0
            return
        }

        // Modo local
        if (query.trim() === "") {
            filteredItems = allItems.slice()
            selectedIndex = customFormat === "f" ? -1 : 0
            filteredItemsChanged()
        } else {
            var q = query.toLowerCase()
            var tokens = tokenize ? q.split(/\s+/).filter(t => t.length > 0) : [q]
            var res = []
            for (var i = 0; i < allItems.length; i++) {
                if (itemMatches(allItems[i], tokens)) res.push(allItems[i])
            }
            filteredItems = res
            selectedIndex = customFormat === "f" ? -1 : 0
            filteredItemsChanged()
        }

        if (autoSelect && listLoadComplete && filteredItems.length === 1 && customFormat !== "f") {
            selectedIndex = 0
            Qt.callLater(launchSelected)
        }
    }

    // ── Construcción de comandos ─────────────────────────────────────────────
    function applyFormat(text) {
        if (customFormat === "q") return '"' + text.replace(/"/g, '\\"') + '"'
        if (customFormat === "e") return "'" + text.replace(/'/g, "'\\''") + "'"
        return text
    }

    function buildPosCommand(item, cmdStr) {
        var cmd = ["/bin/sh", "-c", "eval \"$0\"", cmdStr]
        for (var j = 1; j < argPosition; j++) cmd.push("")
        cmd.push(item)
        return cmd
    }

    function buildStdinCommand(item, cmdStr) {
        return ["/bin/sh", "-c", "printf '%s\\n' \"$0\" | sh -c \"$1\"", item, cmdStr]
    }

    function buildStdinMultiCommand(joined, cmdStr) {
        return ["/bin/sh", "-c", "printf '%s' \"$0\" | sh -c \"$1\"", joined, cmdStr]
    }

    // ── Ejecutar con el ítem seleccionado ────────────────────────────────────
    function launchSelected(execCmdOverride) {
        var cmdStr = execCmdOverride !== undefined && execCmdOverride !== ""
                     ? execCmdOverride
                     : "$CUSTOM_EXEC_CMD"
        // Para overrides, ya viene literal; para default usamos eval del env var
        var resolved = (execCmdOverride !== undefined && execCmdOverride !== "")
                       ? execCmdOverride
                       : null

        if (customFormat === "f") {
            var typed = searchInput.text
            if (resolved !== null) {
                execProc.command = buildPosCommand(typed, resolved)
            } else {
                execProc.command = ["/bin/sh", "-c",
                    "eval \"$CUSTOM_EXEC_CMD\"", "sh"]
                for (var j = 1; j < argPosition; j++) execProc.command.push("")
                execProc.command.push(typed)
            }
            execProc.running = true
            closeLauncher()
            return
        }

        // Multi-select prioritario
        if (multiSelect && selectedValues.length > 0) {
            var joined = selectedValues.join(outputSep)
            var formatted = applyFormat(joined)
            var realCmd = resolved !== null ? resolved : "eval \"$CUSTOM_EXEC_CMD\""
            execProc.command = ["/bin/sh", "-c",
                "printf '%s' \"$0\" | sh -c \"$1\"", formatted, realCmd]
            execProc.running = true
            closeLauncher()
            return
        }

        if (filteredItems.length === 0) {
            if (!noMatchExec) return
            var typedTxt = searchInput.text
            if (typedTxt === "") return
            var formattedTxt = applyFormat(typedTxt)
            var realCmd2 = resolved !== null ? resolved : "eval \"$CUSTOM_EXEC_CMD\""
            execProc.command = ["/bin/sh", "-c",
                "printf '%s\\n' \"$0\" | sh -c \"$1\"", formattedTxt, realCmd2]
            execProc.running = true
            closeLauncher()
            return
        }

        var idx = Math.max(0, Math.min(selectedIndex < 0 ? 0 : selectedIndex, filteredItems.length - 1))
        var toSend = ""
        if (customFormat === "i")      toSend = String(idx)
        else if (customFormat === "d") toSend = String(idx + 1)
        else                            toSend = filteredItems[idx].value
        toSend = applyFormat(toSend)

        var realCmd3 = resolved !== null ? resolved : "eval \"$CUSTOM_EXEC_CMD\""
        execProc.command = ["/bin/sh", "-c",
            "printf '%s\\n' \"$0\" | sh -c \"$1\"", toSend, realCmd3]
        execProc.running = true
        closeLauncher()
    }

    // ── Cerrar el launcher ────────────────────────────────────────────────────
    function closeLauncher() {
        lockWatcher.running = false
        lockRemove.running  = true
    }

    Process {
        id: execProc
        command: ["/bin/sh", "-c", "eval \"$CUSTOM_EXEC_CMD\"", "sh"]
        running: false
    }

    Process {
        id: lockRemove
        command: ["/bin/sh", "-c", "rm -f " + lockFile]
        running: false
        onRunningChanged: if (!running) Qt.quit()
    }

    Process {
        id: lockCheck
        command: ["/bin/sh", "-c",
            "rm -f " + lockFile + "; touch " + lockFile + "; rm -f " + otherLockFile + "; echo new"]
        running: true
        stdout: SplitParser {
            onRead: line => { if (line.trim() === "new") lockWatcher.running = true }
        }
    }

    Process {
        id: lockWatcher
        command: ["/bin/sh", "-c", "exec inotifywait -e delete_self " + lockFile + " 2>/dev/null"]
        running: false
        onExited: (code, status) => { Qt.quit() }
    }

    // Aplicar initialQuery cuando llega tarde
    onInitialQueryChanged: {
        if (initialQuery !== "" && searchInput && searchInput.text === "") {
            searchInput.text = initialQuery
            searchInput.cursorPosition = initialQuery.length
        }
    }

    // ── Ventana ───────────────────────────────────────────────────────────────
    PanelWindow {
        id: win

        WlrLayershell.layer:         WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        WlrLayershell.namespace:     _bgOpacity < 0.49 ? "qsf-custom-launcher" : "qs-custom-launcher"
        exclusionMode:               ExclusionMode.Ignore

        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"

        Component.onCompleted: {
            searchInput.forceActiveFocus()
            if (initialQuery !== "") {
                searchInput.text = initialQuery
                searchInput.cursorPosition = initialQuery.length
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked:    closeLauncher()
        }

        Item {
            id: pill
            width:  customWidth
            height: card.height

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter:   customAnchor === "center" ? parent.verticalCenter : undefined
            anchors.top:              customAnchor === "top"    ? parent.top            : undefined
            anchors.topMargin:        marginTop
            anchors.bottom:           customAnchor === "bottom" ? parent.bottom         : undefined
            anchors.bottomMargin:     marginBottom

            MouseArea { anchors.fill: parent; z: -1 }

            Rectangle {
                id: card

                readonly property int pillH:      52
                readonly property int maxVisible: customLines
                readonly property int itemH:      44
                readonly property int rowImageH:  132
                readonly property int mesgH:      mesgText !== "" ? 22 : 0
                readonly property int resultsH: {
                    var items = filteredItems
                    if (items.length === 0) return 0
                    var n = Math.min(items.length, maxVisible)
                    var h = 0
                    for (var i = 0; i < n; i++) {
                        h += items[i].isImage ? rowImageH : itemH
                    }
                    return h + 8
                }

                readonly property int verticalGap: Math.round(win.height / 8)
                readonly property int maxCardH:    Math.max(200, win.height - 2 * verticalGap)

                width:  parent.width
                height: Math.min(pillH + mesgH + resultsH, maxCardH)

                Behavior on height { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }

                radius: filteredItems.length > 0 ? 20 : pillH / 2
                Behavior on radius { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }

                color: {
                    var op = _bgOpacity
                    switch (_bgColorMode) {
                        case "black": return Qt.rgba(0, 0, 0, op)
                        case "white": return Qt.rgba(1, 1, 1, op)
                        default: return Qt.hsva(Theme.surface.hsvHue,
                                                Math.min(1, Theme.surface.hsvSaturation),
                                                Math.min(1, Theme.surface.hsvValue + 0.07),
                                                op)
                    }
                }
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation,
                                      Theme.text.hsvValue, 0.13)
                border.width: 1

                layer.enabled: true
                layer.effect: MultiEffect {
                    shadowEnabled:          _bgOpacity > 0.49
                    shadowColor:            "#B0000000"
                    shadowBlur:             0.7
                    shadowVerticalOffset:   10
                    shadowHorizontalOffset: 0
                }

                // ── Barra de búsqueda ────────────────────────────────────────
                Item {
                    id: searchRow
                    anchors { top: parent.top; left: parent.left; right: parent.right }
                    height: card.pillH

                    Item {
                        id: customIco
                        anchors {
                            left:           parent.left
                            leftMargin:     customIcon !== "" ? 20 : 0
                            verticalCenter: parent.verticalCenter
                        }
                        width:  customIcon !== "" ? 20 : 0
                        height: 20

                        Image {
                            anchors.fill: parent
                            source:     Theme.iconsPath + customIcon
                            sourceSize: Qt.size(20, 20)
                            fillMode:   Image.PreserveAspectFit
                            smooth:     true
                            mipmap:     true
                            opacity:    0.5
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization:      1.0
                                colorizationColor: Theme.text
                            }
                        }
                    }

                    Text {
                        visible: searchInput.text.length === 0
                        anchors {
                            left:        customIco.right
                            leftMargin:  customIcon !== "" ? 13 : 20
                            right:       sendIco.left; rightMargin: 13
                            verticalCenter: parent.verticalCenter
                        }
                        text:  placeholder
                        color: Theme.muted
                        font { pixelSize: 15; family: Theme.fontFamily }
                        opacity: 0.6
                    }

                    TextInput {
                        id: searchInput
                        property int prevLength: 0   // longitud anterior para detectar nuevo char (modo password)

                        anchors {
                            left:        customIco.right
                            leftMargin:  customIcon !== "" ? 13 : 20
                            right:       sendIco.left; rightMargin: 13
                            verticalCenter: parent.verticalCenter
                        }
                        clip:              true   // recortar overflow horizontal
                        color:             Theme.text
                        selectionColor:    Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                        selectedTextColor: Theme.text
                        font               { pixelSize: 15; family: Theme.fontFamily }
                        verticalAlignment: TextInput.AlignVCenter
                        selectByMouse:     true
                        focus:             true

                        // En password mode: invisible pero recibe foco; los dots animados de abajo lo reemplazan visualmente
                        opacity:           passwordMode ? 0 : 1
                        echoMode:          passwordMode ? TextInput.Password : TextInput.Normal
                        passwordCharacter: "•"

                        onTextChanged: {
                            if (debounceMs <= 0) filterItems(text)
                            else { filterDebounce.interval = debounceMs; filterDebounce.restart() }
                            Qt.callLater(function() { searchInput.prevLength = searchInput.text.length })
                        }

                        Keys.onReturnPressed: launchSelected()
                        Keys.onEnterPressed:  launchSelected()
                        Keys.onEscapePressed: closeLauncher()
                        Keys.onUpPressed: {
                            if (filteredItems.length > 0)
                                selectedIndex = selectedIndex <= 0 ? filteredItems.length - 1 : selectedIndex - 1
                        }
                        Keys.onDownPressed: {
                            if (filteredItems.length > 0)
                                selectedIndex = selectedIndex >= filteredItems.length - 1 ? 0 : selectedIndex + 1
                        }
                        Keys.onPressed: event => {
                            // Tab: multi-select toggle
                            if (multiSelect && event.key === Qt.Key_Tab && filteredItems.length > 0) {
                                var idx = Math.max(0, selectedIndex)
                                var val = filteredItems[idx].value
                                var copy = selectedValues.slice()
                                var pos = copy.indexOf(val)
                                if (pos === -1) copy.push(val)
                                else copy.splice(pos, 1)
                                selectedValues = copy
                                selectedValuesChanged()
                                event.accepted = true
                                return
                            }
                            // Ctrl+1..9: keybinds custom
                            if ((event.modifiers & Qt.ControlModifier)
                                && event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
                                var n = event.key - Qt.Key_0
                                if (keyCustom[n]) {
                                    launchSelected(keyCustom[n])
                                    event.accepted = true
                                }
                            }
                        }

                        cursorDelegate: Component {
                            Rectangle {
                                width: 3
                                radius: 1.5
                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                            }
                        }
                    }

                    // Dots animados (modo CUSTOM_PASSWORD) — réplica del estilo de LockSurface
                    // Wrapper con clip + Row anclado a la derecha: nuevos dots empujan
                    // los viejos hacia la izquierda y se recortan antes del botón send.
                    Item {
                        id: pwdDotsClip
                        visible: passwordMode && searchInput.text.length > 0
                        clip:    true
                        anchors {
                            left:           customIco.right
                            leftMargin:     customIcon !== "" ? 13 : 20
                            right:          sendIco.left; rightMargin: 13
                            verticalCenter: parent.verticalCenter
                        }
                        height: 12

                        Row {
                            id: pwdRow
                            anchors.verticalCenter: parent.verticalCenter
                            // Crece de izquierda a derecha; cuando supera el ancho disponible,
                            // se desplaza a la izquierda para mantener visibles los dots nuevos
                            x: Math.min(0, pwdDotsClip.width - implicitWidth)
                            spacing: 3

                            Repeater {
                                model: searchInput.text.length
                                delegate: Rectangle {
                                    id: pwdDot
                                    required property int index

                                    readonly property bool isNew:
                                        index === searchInput.text.length - 1 &&
                                        searchInput.text.length > searchInput.prevLength

                                    width: 12; height: 12; radius: 6
                                    color: Theme.text
                                    scale: isNew ? 0 : 1

                                    Component.onCompleted: { if (isNew) pwdDotAnim.start() }

                                    NumberAnimation {
                                        id: pwdDotAnim
                                        target: pwdDot; property: "scale"
                                        from: 0; to: 1; duration: 220
                                        easing.type: Easing.OutBack
                                        easing.overshoot: 2.5
                                    }
                                }
                            }
                        }
                    }

                    // Botón send
                    Item {
                        id: sendIco
                        anchors { right: parent.right; rightMargin: 20
                                  verticalCenter: parent.verticalCenter }
                        width: 22; height: 22

                        property bool active:
                            customFormat === "f"
                            || filteredItems.length > 0
                            || (noMatchExec && searchInput.text !== "")
                            || (multiSelect && selectedValues.length > 0)

                        Image {
                            anchors.fill: parent
                            source:     Theme.iconsPath + "send.svg"
                            sourceSize: Qt.size(22, 22)
                            opacity:    sendIco.active ? 1.0 : 0.30
                            Behavior on opacity { NumberAnimation { duration: 160 } }
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization:      1.0
                                colorizationColor: sendIco.active ? Theme.accent : Theme.muted
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape:  Qt.PointingHandCursor
                            onClicked:    launchSelected()
                        }
                    }
                }

                // ── Mensaje secundario (CUSTOM_MESG) ─────────────────────────
                Text {
                    id: mesgLabel
                    visible: mesgText !== ""
                    anchors {
                        top:         searchRow.bottom
                        left:        parent.left;  leftMargin:  20
                        right:       parent.right; rightMargin: 20
                    }
                    height: card.mesgH
                    verticalAlignment: Text.AlignVCenter
                    text:  mesgText
                    color: Theme.muted
                    font  { pixelSize: 12; family: Theme.fontFamily }
                    elide: Text.ElideRight
                    textFormat: customMarkup ? Text.RichText : Text.PlainText
                }

                // ── Separador ──────────────────────────────────────────────
                Rectangle {
                    id: separator
                    visible: filteredItems.length > 0
                    opacity: filteredItems.length > 0 ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                    anchors {
                        top:         mesgLabel.visible ? mesgLabel.bottom : searchRow.bottom
                        left:        parent.left;  leftMargin:  16
                        right:       parent.right; rightMargin: 16
                    }
                    height: 1
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation,
                                   Theme.text.hsvValue, 0.10)
                }

                // ── Lista de resultados ────────────────────────────────────
                ListView {
                    id: resultsList
                    visible: filteredItems.length > 0
                    clip:    true

                    anchors {
                        top:          mesgLabel.visible ? mesgLabel.bottom : searchRow.bottom
                        topMargin:    4
                        left:         parent.left;      leftMargin:   8
                        right:        parent.right;     rightMargin:  8
                        bottom:       parent.bottom;    bottomMargin: 4
                    }

                    model:        filteredItems
                    currentIndex: selectedIndex
                    interactive:  false

                    onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
                    onModelChanged:        positionViewAtBeginning()

                    ScrollBar.vertical: ScrollBar {
                        policy: filteredItems.length > 6 ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                        interactive: false
                        contentItem: Rectangle {
                            implicitWidth:  3
                            implicitHeight: 40
                            radius:         1.5
                            color: Qt.hsva(Theme.accent.hsvHue,
                                           Theme.accent.hsvSaturation,
                                           Theme.accent.hsvValue, 0.65)
                        }
                    }

                    MouseArea {
                        anchors.fill:            parent
                        propagateComposedEvents: true
                        onWheel: wheel => {
                            if (filteredItems.length === 0) return
                            if (wheel.angleDelta.y < 0)
                                selectedIndex = selectedIndex >= filteredItems.length - 1 ? 0 : selectedIndex + 1
                            else if (wheel.angleDelta.y > 0)
                                selectedIndex = selectedIndex <= 0 ? filteredItems.length - 1 : selectedIndex - 1
                        }
                        onClicked: mouse => mouse.accepted = false
                    }

                    delegate: Rectangle {
                        required property var modelData
                        required property int index

                        readonly property bool isSel:    index === selectedIndex
                        readonly property bool isMarked: multiSelect && selectedValues.indexOf(modelData.value) !== -1
                        readonly property bool isImage:  modelData.isImage === true

                        width:  resultsList.width - (resultsList.contentHeight > resultsList.height ? 6 : 0)
                        height: isImage ? card.rowImageH : card.itemH
                        radius: 10

                        color: isSel
                            ? Qt.hsva(Theme.accent.hsvHue,
                                      Math.min(1, Theme.accent.hsvSaturation),
                                      Math.min(1, Theme.accent.hsvValue), 0.18)
                            : rowHov.containsMouse
                              ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation,
                                        Theme.text.hsvValue, 0.07)
                              : "transparent"
                        Behavior on color { ColorAnimation { duration: 100 } }

                        HoverHandler { id: rowHov }

                        // Barra lateral de selección
                        Rectangle {
                            visible: isSel
                            anchors { left: parent.left; leftMargin: 3
                                      verticalCenter: parent.verticalCenter }
                            width: 3; height: 22; radius: 2
                            color: Theme.accent
                        }

                        // Indicador de marcado (multi-select)
                        Rectangle {
                            visible: isMarked
                            anchors { right: parent.right; rightMargin: 12
                                      verticalCenter: parent.verticalCenter }
                            width: 8; height: 8; radius: 4
                            color: Theme.accent
                        }

                        // Ícono por fila (CUSTOM_ICONS_IN_ROWS) — pequeño, a la izquierda
                        Image {
                            id: rowIcon
                            visible: iconsInRows && !isImage && (modelData.icon || "") !== ""
                            anchors {
                                left:           parent.left;  leftMargin: 16
                                verticalCenter: parent.verticalCenter
                            }
                            width:  visible ? 18 : 0
                            height: 18
                            source: visible ? Theme.iconsPath + modelData.icon : ""
                            sourceSize: Qt.size(18, 18)
                            fillMode:   Image.PreserveAspectFit
                            smooth:     true
                            mipmap:     true
                        }

                        // Thumbnail grande (CUSTOM_IMAGES_IN_ROWS) — centrado, aspect ratio
                        ClippingRectangle {
                            id: thumbBox
                            visible: isImage

                            readonly property int  thumbH:    112
                            readonly property int  thumbMaxW: 240
                            readonly property real imgRatio:
                                thumbImg.implicitHeight > 0
                                    ? thumbImg.implicitWidth / thumbImg.implicitHeight
                                    : 1

                            anchors.centerIn: parent
                            width:  Math.min(thumbMaxW, Math.max(thumbH, Math.round(thumbH * imgRatio)))
                            height: thumbH
                            radius: 8
                            color:  Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation,
                                            Theme.surface.hsvValue, 0.5)

                            Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                            Image {
                                id: thumbImg
                                anchors.fill: parent
                                source:       isImage ? "file://" + modelData.imgPath : ""
                                fillMode:     Image.PreserveAspectCrop
                                smooth:       true
                                mipmap:       true
                                asynchronous: true
                                visible:      status === Image.Ready
                            }

                            Image {
                                anchors.centerIn: parent
                                visible:    isImage && thumbImg.status !== Image.Ready
                                width:      48; height: 48
                                source:     Theme.iconsPath + "image.svg"
                                sourceSize: Qt.size(48, 48)
                                opacity:    0.5
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization:      1.0
                                    colorizationColor: Theme.text
                                }
                            }
                        }

                        // Texto principal (oculto en filas con imagen)
                        Text {
                            visible: !isImage
                            anchors {
                                left:  parent.left
                                leftMargin: rowIcon.visible ? 44 : 16
                                right: parent.right; rightMargin: isMarked ? 30 : 16
                                verticalCenter: parent.verticalCenter
                            }
                            text:  modelData.display || ""
                            color: isSel ? Theme.accent : Theme.text
                            font  { pixelSize: 14; family: Theme.fontFamily }
                            elide: Text.ElideRight
                            textFormat: customMarkup ? Text.RichText : Text.PlainText
                            Behavior on color { ColorAnimation { duration: 100 } }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape:  Qt.PointingHandCursor
                            onClicked: {
                                selectedIndex = index
                                launchSelected()
                            }
                        }
                    }
                }
            }
        }
    }
}
