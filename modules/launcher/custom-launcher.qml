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
//   qs -p ~/.config/quickshell/modules/launcher/custom-launcher.qml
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
import Quickshell.Hyprland
import QtQuick.Controls
import QtQuick.Effects

ShellRoot {
    id: root

    // ── Soporte Multi-Monitor Dinámico ────────────────────────────────────────
    property ShellScreen targetScreen: null
    property ShellScreen pendingTargetScreen: null
    property real monitorOpacity: 1.0
    readonly property bool hasFullscreenWindow: (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.hasFullscreen) ? true : false

    onHasFullscreenWindowChanged: {
        if (win.visible && searchInput) {
            searchInput.forceActiveFocus();
        }
    }

    function resolveFocusedScreen(): ShellScreen {
        var scrs = Quickshell.screens;
        if (!scrs || scrs.length === 0) return null;
        if (scrs.length === 1) return scrs[0];
        if (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name) {
            var found = scrs.find(s => s.name === Hyprland.focusedMonitor.name);
            if (found) return found;
        }
        return scrs[0];
    }

    function isDifferentMonitor(focused: ShellScreen): bool {
        if (!focused || !targetScreen) return false;
        if (Quickshell.screens && Quickshell.screens.length <= 1) return false;
        return focused.name !== targetScreen.name;
    }

    function migrateToMonitor(screen: ShellScreen) {
        if (!screen) return;
        pendingTargetScreen = screen;
        monitorOpacity = 0.0;
        migrateTimer.restart();
    }

    Timer {
        id: migrateTimer
        interval: 100
        repeat: false
        onTriggered: {
            win.visible = false;
            root.targetScreen = root.pendingTargetScreen;
            root.pendingTargetScreen = null;
            remapTimer.restart();
        }
    }

    Timer {
        id: remapTimer
        interval: 35
        repeat: false
        onTriggered: {
            if (resultsList) {
                resultsList.mouseNavActive = false;
                resultsList.lastGlobalX = -1;
                resultsList.lastGlobalY = -1;
            }
            win.visible = true;
            root.monitorOpacity = 1.0;
            Qt.callLater(function() {
                if (searchInput) searchInput.forceActiveFocus();
            });
        }
    }

    Connections {
        target: HyprlandEvents
        enabled: win.visible
        function onFocusedMonChanged() {
            if (win.visible && !migrateTimer.running && !remapTimer.running) {
                var focused = root.resolveFocusedScreen();
                if (root.isDifferentMonitor(focused)) {
                    root.migrateToMonitor(focused);
                }
            }
        }
    }

    // ── Instancia única ───────────────────────────────────────────────────────
    readonly property string _xdgDir: Quickshell.env("XDG_RUNTIME_DIR") || "/dev/shm"
    readonly property string lockFile:      _xdgDir + "/qs-custom-launcher.lock"
    readonly property string otherLockFile: _xdgDir + "/qs-app-launcher.lock"

    // ── Estado global ─────────────────────────────────────────────────────────
    property var    allItems:      []
    property var    filteredItems: []
    property int    selectedIndex: 0
    property string placeholder:   Quickshell.env("CUSTOM_PLACEHOLDER") || "Selecciona una opción..."
    property string customIcon:    Quickshell.env("CUSTOM_ICON") || ""
    property string customFormat:  "s"
    property int    argPosition:   1
    property string customListCmd: Quickshell.env("CUSTOM_LIST_CMD") || ""
    property string customExecCmd: Quickshell.env("CUSTOM_EXEC_CMD") || ""
    property var    prevItems:     []
    property string prevPlaceholder: ""
    property string prevIcon:      ""
    property string prevMesgText:  ""
    property real   activeOpacity: 1.0
    Behavior on activeOpacity {
        enabled: Theme.animationsEnabled
         id: activeAnim; NumberAnimation { duration: 150 } }
    property real   prevOpacity:   0.0
    Behavior on prevOpacity {
        enabled: Theme.animationsEnabled
         id: prevAnim; NumberAnimation { duration: 150 } }
    property int    resultsHeight: 0
    property bool   isFadingOut:   false
    // ── Pop animation state ──────────────────────────────────────────────────
    property real _popScale:   0.75
    property real _popOpacity: 0.0
    property bool _isClosing:  false

    // ── Cooldown del scrollbar en la animación inicial de apertura/expansión ──
    property bool _scrollbarReady: false

    Timer {
        id: scrollbarCooldownTimer
        interval: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 350 : 0
        repeat: false
        onTriggered: {
            if (!cardHeightAnim.running) {
                root._scrollbarReady = true
            }
        }
    }

    onResultsHeightChanged: {
        if (resultsHeight > 0 && !root._scrollbarReady) {
            scrollbarCooldownTimer.restart()
        }
    }

    // Fase 1
    property int    customLines:    8
    property string initialQuery:   Quickshell.env("CUSTOM_INITIAL_QUERY") || ""
    property bool   passwordMode:   {
        var v = Quickshell.env("CUSTOM_PASSWORD");
        if (!v) return false;
        var s = String(v).trim().toLowerCase();
        return s === "1" || s === "true" || s === "yes" || s === "on";
    }
    property string mesgText:       Quickshell.env("CUSTOM_MESG") || ""
    property bool   noMatchExec:    {
        var v = Quickshell.env("CUSTOM_NO_MATCH_EXEC");
        if (!v) return false;
        var s = String(v).trim().toLowerCase();
        return s === "1" || s === "true" || s === "yes" || s === "on";
    }
    property string displaySep:     {
        var v = Quickshell.env("CUSTOM_DISPLAY_SEP");
        return (v !== null && v !== "") ? v : "|||";
    }
    property string itemSep:        "\n"
    property bool   autoSelect:     {
        var v = Quickshell.env("CUSTOM_AUTO_SELECT");
        if (!v) return false;
        var s = String(v).trim().toLowerCase();
        return s === "1" || s === "true" || s === "yes" || s === "on";
    }
    property bool   listLoadComplete: false
    property bool   closeOnExec:    {
        var v = Quickshell.env("CUSTOM_CLOSE_ON_EXEC");
        if (v === null || v === "") return true;
        var s = String(v).trim().toLowerCase();
        return s === "1" || s === "true" || s === "yes" || s === "on";
    }

    // Fase 2
    property int    debounceMs:     0
    property string execSearchCmd:  Quickshell.env("CUSTOM_EXEC_SEARCH_CMD") || ""
    property bool   tokenize:       {
        var v = Quickshell.env("CUSTOM_TOKENIZE");
        if (!v) return false;
        var s = String(v).trim().toLowerCase();
        return s === "1" || s === "true" || s === "yes" || s === "on";
    }
    property string matchMode:      "substring"

    // Fase 3
    property bool   multiSelect:    {
        var v = Quickshell.env("CUSTOM_MULTI_SELECT");
        if (!v) return false;
        var s = String(v).trim().toLowerCase();
        return s === "1" || s === "true" || s === "yes" || s === "on";
    }
    property string outputSep:      Quickshell.env("CUSTOM_OUTPUT_SEP") || "\n"
    property var    selectedValues: []
    property var    keyCustom:      ({})
    property bool   iconsInRows:    {
        var v = Quickshell.env("CUSTOM_ICONS_IN_ROWS");
        if (!v) return false;
        var s = String(v).trim().toLowerCase();
        return s === "1" || s === "true" || s === "yes" || s === "on";
    }
    property bool   imagesInRows:   {
        var v = Quickshell.env("CUSTOM_IMAGES_IN_ROWS");
        if (!v) return false;
        var s = String(v).trim().toLowerCase();
        return s === "1" || s === "true" || s === "yes" || s === "on";
    }
    property bool   iconsColorize:   {
        var v = Quickshell.env("CUSTOM_ICONS_COLORIZE");
        if (!v) return false;
        var s = String(v).trim().toLowerCase();
        return s === "1" || s === "true" || s === "yes" || s === "on";
    }

    // Fase 4
    property int    customWidth:    560
    property string customAnchor:   "center"
    property int    marginTop:      80
    property int    marginBottom:   80
    property bool   customMarkup:   {
        var v = Quickshell.env("CUSTOM_MARKUP");
        if (!v) return false;
        var s = String(v).trim().toLowerCase();
        return s === "1" || s === "true" || s === "yes" || s === "on";
    }

    // ── Fase 5: Filtrado de acentos ───────────────────────────────────────────
    property bool ignoreAccents: {
        var v = Quickshell.env("CUSTOM_IGNORE_ACCENTS");
        if (v === null || v === "") return true; // Activo por defecto
        var s = String(v).trim().toLowerCase();
        return s === "1" || s === "true" || s === "yes" || s === "on";
    }

    function cleanText(str) {
        if (!str) return "";
        if (!ignoreAccents) return str.toLowerCase();
        return str.normalize("NFD")
                  .replace(/[\u0300-\u036f]/g, "")
                  .toLowerCase()
                  .replace(/[.,\/#!$%\^&\*;:{}=\-_`~()]/g, "");
    }

    // ── Component.onCompleted ────────────────────────────────────────────────
    Component.onCompleted: {
        scrollbarCooldownTimer.start()
        // Read format
        var rawFormat = (Quickshell.env("CUSTOM_FORMAT") || "s").trim()
        if (rawFormat.charAt(0) === "f") {
            customFormat = "f"
            selectedIndex = -1
            var numStr = rawFormat.substring(1)
            var num = numStr === "" ? 1 : parseInt(numStr, 10)
            argPosition = (isNaN(num) || num < 1) ? 1 : num
        } else {
            customFormat = rawFormat
        }

        // Read lines
        var linesEnv = Quickshell.env("CUSTOM_LINES")
        if (linesEnv) {
            var n = parseInt(linesEnv.trim(), 10)
            if (!isNaN(n) && n >= 1) customLines = n
        }

        // Read itemSep
        var sepEnv = Quickshell.env("CUSTOM_SEP")
        if (sepEnv && sepEnv !== "") {
            if (sepEnv === "\\0" || sepEnv.toUpperCase() === "NUL") {
                itemSep = "\0"
            } else {
                itemSep = sepEnv
            }
        }

        // Read debounceMs
        var dbEnv = Quickshell.env("CUSTOM_DEBOUNCE_MS")
        if (dbEnv) {
            var n2 = parseInt(dbEnv.trim(), 10)
            if (!isNaN(n2) && n2 >= 0) debounceMs = n2
        }

        // Read matchMode
        var matchEnv = Quickshell.env("CUSTOM_MATCH")
        if (matchEnv) {
            var v = matchEnv.trim().toLowerCase()
            if (v === "substring" || v === "prefix" || v === "fuzzy") matchMode = v
        }

        // Read keyCustom (CUSTOM_KEY_CUSTOM_1..9)
        var keys = {}
        for (var i = 1; i <= 9; i++) {
            var val = Quickshell.env("CUSTOM_KEY_CUSTOM_" + i)
            if (val && val !== "") {
                keys[i] = val
            }
        }
        keyCustom = keys

        // Read customWidth
        var wEnv = Quickshell.env("CUSTOM_WIDTH")
        if (wEnv) {
            var n3 = parseInt(wEnv.trim(), 10)
            if (!isNaN(n3) && n3 >= 100) customWidth = n3
        }

        // Read customAnchor
        var ancEnv = Quickshell.env("CUSTOM_ANCHOR")
        if (ancEnv) {
            var v2 = ancEnv.trim().toLowerCase()
            if (v2 === "top" || v2 === "center" || v2 === "bottom") customAnchor = v2
        }

        // Read marginTop
        var mtEnv = Quickshell.env("CUSTOM_MARGIN_TOP")
        if (mtEnv) {
            var n4 = parseInt(mtEnv.trim(), 10)
            if (!isNaN(n4) && n4 >= 0) marginTop = n4
        }

        // Read marginBottom
        var mbEnv = Quickshell.env("CUSTOM_MARGIN_BOTTOM")
        if (mbEnv) {
            var n5 = parseInt(mbEnv.trim(), 10)
            if (!isNaN(n5) && n5 >= 0) marginBottom = n5
        }

        // Trigger dynamic search if active
        if (execSearchCmd !== "") {
            listProc.running = false
            filterItems("")
        }
    }

    // ── Helpers ──────────────────────────────────────────────────────────────
    function envBool(s) {
        if (!s) return false
        var v = String(s).trim().toLowerCase()
        return v === "1" || v === "true" || v === "yes" || v === "on"
    }

    function parseLine(line) {
        var parts = displaySep !== "" ? line.split(displaySep) : [line]
        var icon = "", iconColor = "", display, value, imgPath = "", isImage = false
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
                var iconParts = parts[0].split("::")
                icon = iconParts[0]
                iconColor = iconParts.length > 1 ? iconParts[1] : ""
                display = parts[1]
                value = parts.slice(2).join(displaySep)
            } else if (parts.length === 2) {
                var iconParts = parts[0].split("::")
                icon = iconParts[0]
                iconColor = iconParts.length > 1 ? iconParts[1] : ""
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
        return {
            icon: icon,
            iconColor: iconColor,
            display: display,
            cleanDisplay: cleanText(display),
            value: value,
            isImage: isImage,
            imgPath: imgPath
        }
    }

    // Líneas crudas para poder reparsear si las flags llegan tarde (race con env readers)
    property var _rawLines: []

    function parseProtocolHeader(headerContent) {
        var parts = headerContent.split("\u001f")
        if (parts.length < 2) return
        var option = parts[0].trim()
        var value = parts[1]
        
        if (option === "prompt") {
            placeholder = value
        } else if (option === "message") {
            mesgText = value
        } else if (option === "icon") {
            customIcon = value
        } else if (option === "display-sep" || option === "delim") {
            displaySep = value
        } else if (option === "markup-rows") {
            customMarkup = envBool(value)
        } else if (option === "no-custom") {
            noMatchExec = envBool(value)
        } else if (option === "auto-select") {
            autoSelect = envBool(value)
        }
    }

    function pushItem(line) {
        if (line === "") return
        if (line.charCodeAt(0) === 0) {
            parseProtocolHeader(line.substring(1))
            return
        }
        _rawLines.push(line)
        var it = parseLine(line)
        allItems.push(it)

        // Fast-path arranque: emitir los primeros 16 ítems para llenar el viewport de inmediato
        if (allItems.length === 16) {
            flushLoadedItems()
        }
    }

    function flushLoadedItems() {
        allItemsChanged()
        if (execSearchCmd !== "") {
            filteredItems = allItems.slice()
            filteredItemsChanged()
        } else {
            if (searchInput.text.trim() === "") {
                filteredItems = allItems.slice()
                filteredItemsChanged()
            } else {
                filterItems(searchInput.text)
            }
        }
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

    // ── Apariencia: leer applauncher.conf directamente ────────────────────────
    // Este ShellRoot corre como proceso aparte de la shell principal, por lo que
    // la instancia local de AppService puede no tener su FileView listo cuando se
    // evalúa el binding del card. Leemos el .conf una vez con watchChanges=true
    // para tener el control total sin depender del singleton.
    property real   _bgOpacity:   0.75
    readonly property real effectiveBgOpacity: GamemodeService.gamemodeActive ? 1.0 : _bgOpacity

    property int _compactRadius: 28
    property int _expandedRadius: 20
    property int _highlightRadius: 10

    readonly property int effectiveCompactRadius: {
        var envV = Quickshell.env("CUSTOM_COMPACT_RADIUS");
        var val = (envV !== null && envV !== "" && !isNaN(parseInt(envV))) ? parseInt(envV) : _compactRadius;
        if (val === -1) return HyprlandConfig.rounding;
        return Math.max(0, val);
    }

    readonly property int effectiveExpandedRadius: {
        var envV = Quickshell.env("CUSTOM_EXPANDED_RADIUS");
        var val = (envV !== null && envV !== "" && !isNaN(parseInt(envV))) ? parseInt(envV) : _expandedRadius;
        if (val === -1) return HyprlandConfig.rounding;
        return Math.max(0, val);
    }

    readonly property int effectiveHighlightRadius: {
        var envV = Quickshell.env("CUSTOM_HIGHLIGHT_RADIUS");
        var val = (envV !== null && envV !== "" && !isNaN(parseInt(envV))) ? parseInt(envV) : _highlightRadius;
        if (val === -1) return HyprlandConfig.rounding;
        return Math.max(0, val);
    }

    property bool _showSeparator: true
    property bool _showHighlightIndicator: true

    readonly property bool showSeparator: {
        var envV = Quickshell.env("CUSTOM_SHOW_SEPARATOR");
        if (envV !== null && envV !== "") return envV === "1" || envV === "true";
        return _showSeparator;
    }

    readonly property bool showHighlightIndicator: {
        var envV = Quickshell.env("CUSTOM_SHOW_HIGHLIGHT_INDICATOR");
        if (envV !== null && envV !== "") return envV === "1" || envV === "true";
        return _showHighlightIndicator;
    }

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
                if (k === "bgOpacity") {
                    var n = parseFloat(v)
                    if (!isNaN(n)) _bgOpacity = n
                } else if (k === "compactRadius") {
                    var cr = parseInt(v)
                    if (!isNaN(cr)) _compactRadius = cr
                } else if (k === "expandedRadius") {
                    var er = parseInt(v)
                    if (!isNaN(er)) _expandedRadius = er
                } else if (k === "highlightRadius") {
                    var hr = parseInt(v)
                    if (!isNaN(hr)) _highlightRadius = hr
                } else if (k === "show_separator") {
                    _showSeparator = v === "true"
                } else if (k === "show_highlight_indicator") {
                    _showHighlightIndicator = v === "true"
                }
            }
        }
        onFileChanged: reload()
    }

    // ── Cargar lista desde CUSTOM_LIST_CMD (modo estático) ────────────────────
    Process {
        id: listProc
        command: ["/bin/sh", "-c",
            "_f=$(mktemp \"" + _xdgDir + "/qs-list-XXXXXX.sh\"); " +
            "printf '%s' \"$CUSTOM_LIST_CMD\" > \"$_f\"; sh \"$_f\"; rm -f \"$_f\""]
        running: execSearchCmd === ""
        stdout: SplitParser {
            splitMarker: itemSep
            onRead: line => pushItem(line)
        }
        onRunningChanged: {
            if (!running) {
                flushLoadedItems()
                listLoadComplete = true
                activeOpacity = 1.0
                if (autoSelect && filteredItems.length === 1 && customFormat !== "f") {
                    selectedIndex = 0
                    Qt.callLater(launchSelected)
                }
            }
        }
    }

    Process {
        id: searchProc
        running: false
        stdout: SplitParser {
            splitMarker: itemSep
            onRead: line => pushItem(line)
        }
        onRunningChanged: {
            if (!running) {
                flushLoadedItems()
                listLoadComplete = true
                activeOpacity = 1.0
            }
        }
    }

    // ── Debounce timer ───────────────────────────────────────────────────────
    Timer {
        id: filterDebounce
        repeat: false
        onTriggered: filterItems(searchInput.text)
    }

    // ── Lógica de matching y ranking ─────────────────────────────────────────
    function fuzzyMatch(needle, hay) {
        var i = 0, j = 0
        while (i < needle.length && j < hay.length) {
            if (needle.charAt(i) === hay.charAt(j)) i++
            j++
        }
        return i === needle.length
    }

    function calculateItemScore(item, tokens) {
        var score = 0
        var display = (item && item.cleanDisplay !== undefined) ? item.cleanDisplay : cleanText(item.display || "")
        
        for (var t = 0; t < tokens.length; t++) {
            var token = tokens[t]
            if (token === "") continue
            
            var exactIdx = display.indexOf(token)
            if (exactIdx === 0) {
                // Prefix match: very strong
                score += 1000 - display.length // prefer shorter strings for exact prefix matches
            } else if (exactIdx > 0 && matchMode !== "prefix") {
                // Substring match: strong
                score += 500 - exactIdx - display.length
            } else if (matchMode === "fuzzy") {
                // Fuzzy subsequence scoring
                var tokenScore = 0
                var needleIdx = 0
                var lastMatchIdx = -1
                var firstMatchIdx = -1
                var consecutiveCount = 0
                
                for (var j = 0; j < display.length && needleIdx < token.length; j++) {
                    if (display.charAt(j) === token.charAt(needleIdx)) {
                        if (firstMatchIdx === -1) {
                            firstMatchIdx = j
                        }
                        
                        var charScore = 10
                        // Bonus for consecutive matches
                        if (lastMatchIdx !== -1 && j === lastMatchIdx + 1) {
                            consecutiveCount++
                            charScore += 20 * consecutiveCount
                        } else {
                            consecutiveCount = 0
                        }
                        
                        // Bonus for matching at word boundary
                        if (j === 0 || display.charAt(j-1) === ' ' || display.charAt(j-1) === '/' || display.charAt(j-1) === '-' || display.charAt(j-1) === '_') {
                            charScore += 30
                        }
                        
                        tokenScore += charScore
                        lastMatchIdx = j
                        needleIdx++
                    }
                }
                
                if (needleIdx === token.length) {
                    var distance = lastMatchIdx - firstMatchIdx + 1
                    tokenScore -= distance
                    tokenScore -= firstMatchIdx
                    score += tokenScore
                } else {
                    return -1
                }
            } else {
                return -1
            }
        }
        return score
    }

    // ── Filtrar ítems ────────────────────────────────────────────────────────
    function filterItems(query) {
        if (resultsList) {
            resultsList.mouseNavActive = false
        }
        // Modo exec-search: relanzar proceso con query como $1
        if (execSearchCmd !== "") {
            if (searchProc.running) searchProc.running = false
            allItems = []
            filteredItems = []
            allItemsChanged()
            filteredItemsChanged()
            searchProc.command = ["/bin/sh", "-c", "eval \"$0\"", execSearchCmd, query]
            searchProc.running = true
            selectedIndex = customFormat === "f" ? -1 : 0
            return
        }

        // Modo local con limpieza de acentos/signos
        var q = cleanText(query)
        if (q.trim() === "") {
            filteredItems = allItems.slice()
            selectedIndex = customFormat === "f" ? -1 : 0
            filteredItemsChanged()
        } else {
            var tokens = tokenize ? q.split(/\s+/).filter(t => t.length > 0) : [q]
            var scoredResults = []
            for (var i = 0; i < allItems.length; i++) {
                var score = calculateItemScore(allItems[i], tokens)
                if (score >= 0) {
                    scoredResults.push({ item: allItems[i], score: score })
                }
            }
            
            // Ordenar de forma descendente por puntuación
            scoredResults.sort(function(a, b) {
                return b.score - a.score
            })
            
            var res = []
            for (var j = 0; j < scoredResults.length; j++) {
                res.push(scoredResults[j].item)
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
        var resolved = (execCmdOverride !== undefined && execCmdOverride !== "")
                       ? execCmdOverride
                       : null

        if (customFormat === "f") {
            var typed = searchInput.text
            var targetCmd = resolved !== null ? resolved : customExecCmd
            Quickshell.execDetached(buildPosCommand(typed, targetCmd))
            if (closeOnExec) closeLauncher()
            return
        }

        // Multi-select prioritario
        if (multiSelect && selectedValues.length > 0) {
            var joined = selectedValues.join(outputSep)
            var formatted = applyFormat(joined)
            var realCmd = resolved !== null ? resolved : customExecCmd
            Quickshell.execDetached(["/bin/sh", "-c",
                "printf '%s' \"$0\" | sh -c \"$1\"", formatted, realCmd])
            if (closeOnExec) closeLauncher()
            return
        }

        if (filteredItems.length === 0) {
            if (!noMatchExec) return
            var typedTxt = searchInput.text
            if (typedTxt === "") return
            var formattedTxt = applyFormat(typedTxt)
            var realCmd2 = resolved !== null ? resolved : customExecCmd
            Quickshell.execDetached(["/bin/sh", "-c",
                "printf '%s\\n' \"$0\" | sh -c \"$1\"", formattedTxt, realCmd2])
            if (closeOnExec) closeLauncher()
            return
        }

        var idx = Math.max(0, Math.min(selectedIndex < 0 ? 0 : selectedIndex, filteredItems.length - 1))
        var toSend = ""
        if (customFormat === "i")      toSend = String(idx)
        else if (customFormat === "d") toSend = String(idx + 1)
        else                            toSend = filteredItems[idx].value
        toSend = applyFormat(toSend)

        var realCmd3 = resolved !== null ? resolved : customExecCmd
        Quickshell.execDetached(["/bin/sh", "-c",
            "printf '%s\\n' \"$0\" | sh -c \"$1\"", toSend, realCmd3])
        if (closeOnExec) closeLauncher()
    }

    // ── Cerrar el launcher ────────────────────────────────────────────────────
    function closeLauncher() {
        if (_isClosing) return
        _isClosing = true
        _popScale = 0.75
        _popOpacity = 0.0
        _closeAnimTimer.restart()
    }

    Timer {
        id: _closeAnimTimer
        interval: 280
        repeat: false
        onTriggered: root._doClose()
    }

    function _doClose() {
        _isClosing = false
        if (resultsList) {
            resultsList.mouseNavActive = false
            resultsList.lastGlobalX = -1
            resultsList.lastGlobalY = -1
        }
        lockWatcher.running = false
        lockRemove.running  = true
    }

    readonly property string _launcherPath: (Quickshell.env("HOME") || "") + "/.config/quickshell/modules/launcher/custom-launcher.qml"

    Process {
        id: ipcForwarder
        command: ["/bin/sh", "-c",
            "JSON_DATA=\$(python3 -B -c 'import json, os; print(json.dumps({k: v for k, v in os.environ.items() if k.startswith(\"CUSTOM_\")}))'); " +
            "qs ipc -p \"" + _launcherPath + "\" call custom-launcher refresh \"\$JSON_DATA\""]
        running: false
        onExited: (code, status) => { Qt.quit() }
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
            "L='" + lockFile + "'; " +
            "if [ -f \"\$L\" ] && PID=\$(cat \"\$L\" 2>/dev/null) && [ -n \"\$PID\" ] " +
            "&& kill -0 \"\$PID\" 2>/dev/null && grep -q 'custom-launcher.qml' \"/proc/\$PID/cmdline\" 2>/dev/null; then " +
            "  echo exists; " +
            "else " +
            "  echo \"\$PPID\" > \"\$L\"; rm -f " + otherLockFile + "; echo new; " +
            "fi"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                var t = line.trim();
                if (t === "exists") {
                    ipcForwarder.running = true
                } else if (t === "new") {
                    root.targetScreen = root.resolveFocusedScreen()
                    root.monitorOpacity = 1.0
                    // Set initial pop state BEFORE making visible
                    root._popScale = 0.75
                    root._popOpacity = 0.0
                    win.visible = true
                    // Trigger spring to final values on next frame
                    Qt.callLater(function() {
                        root._popScale = 1.0
                        root._popOpacity = 1.0
                    })
                    lockWatcher.running = true
                }
            }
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
        screen: root.targetScreen ?? root.resolveFocusedScreen()
        visible: false

        WlrLayershell.layer:         WlrLayer.Overlay
        WlrLayershell.keyboardFocus: (win.visible && !root._isClosing) ? (root.hasFullscreenWindow ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand) : WlrKeyboardFocus.None
        WlrLayershell.namespace:     effectiveBgOpacity < 0.49 ? "qsf-custom-launcher" : "qs-custom-launcher"
        exclusionMode:               ExclusionMode.Ignore

        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"

        onVisibleChanged: {
            if (visible) {
                searchInput.forceActiveFocus()
                Qt.callLater(() => {
                    if (searchInput) searchInput.forceActiveFocus()
                })
            }
        }

        Component.onCompleted: {
            if (visible) {
                searchInput.forceActiveFocus()
            }
            if (initialQuery !== "") {
                searchInput.text = initialQuery
                searchInput.cursorPosition = initialQuery.length
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: {
                if (sharedContextMenu.visible) {
                    sharedContextMenu.close()
                } else {
                    closeLauncher()
                }
            }
        }

        Item {
            id: pill
            width:  customWidth
            height: card.height
            opacity: root.monitorOpacity * root._popOpacity
            scale: root._popScale

            Behavior on scale {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                SpringAnimation {
                    spring:  6.00
                    damping: 0.45
                    mass:    1.00
                    epsilon: 1.00
                }
            }

            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
            }

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter:   customAnchor === "center" ? parent.verticalCenter : undefined
            anchors.top:              customAnchor === "top"    ? parent.top            : undefined
            anchors.topMargin:        marginTop
            anchors.bottom:           customAnchor === "bottom" ? parent.bottom         : undefined
            anchors.bottomMargin:     marginBottom

            MouseArea {
                anchors.fill: parent
                z: -1
                onClicked: {
                    if (sharedContextMenu.visible) {
                        sharedContextMenu.close()
                    }
                }
            }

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
                    return h + 16
                }

                readonly property int verticalGap: Math.round(win.height / 8)
                readonly property int maxCardH:    Math.max(200, win.height - 2 * verticalGap)

                width:  parent.width
                height: Math.min(pillH + mesgH + root.resultsHeight, maxCardH)

                Behavior on height {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    SpringAnimation {
                        id: cardHeightAnim
                        spring: 8.0
                        damping: 0.88
                        mass: 0.50
                        epsilon: 0.5
                        onRunningChanged: {
                            if (!running && !scrollbarCooldownTimer.running) {
                                root._scrollbarReady = true
                            }
                        }
                    }
                }

                radius: root.resultsHeight > 0 ? root.effectiveExpandedRadius : root.effectiveCompactRadius
                Behavior on radius {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    SpringAnimation {
                        spring: 8.0
                        damping: 0.88
                        mass: 0.50
                        epsilon: 0.5
                    }
                }

                color: Qt.hsva(Theme.surface.hsvHue,
                               Math.min(1, Theme.surface.hsvSaturation),
                               Math.min(1, Theme.surface.hsvValue + 0.07),
                               effectiveBgOpacity)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation,
                                      Theme.text.hsvValue, 0.13)
                border.width: 1

                layer.enabled: true
                layer.effect: MultiEffect {
                    shadowEnabled:          false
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
                            // Active icon
                            anchors.fill: parent
                            source:     customIcon !== "" ? Theme.iconsPath + customIcon : ""
                            sourceSize: Qt.size(20, 20)
                            fillMode:   Image.PreserveAspectFit
                            smooth:     true
                            mipmap:     true
                            opacity:    0.5 * root.activeOpacity
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization:      1.0
                                colorizationColor: Theme.text
                            }
                        }

                        Image {
                            // Previous icon (cross-fade)
                            anchors.fill: parent
                            source:     prevIcon !== "" ? Theme.iconsPath + prevIcon : ""
                            sourceSize: Qt.size(20, 20)
                            fillMode:   Image.PreserveAspectFit
                            smooth:     true
                            mipmap:     true
                            opacity:    0.5 * root.prevOpacity
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization:      1.0
                                colorizationColor: Theme.text
                            }
                        }
                    }

                    Text {
                        // Active placeholder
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
                        opacity: 0.6 * root.activeOpacity
                    }

                    Text {
                        // Previous placeholder (cross-fade)
                        visible: searchInput.text.length === 0 && prevPlaceholder !== ""
                        anchors {
                            left:        customIco.right
                            leftMargin:  customIcon !== "" ? 13 : 20
                            right:       sendIco.left; rightMargin: 13
                            verticalCenter: parent.verticalCenter
                        }
                        text:  prevPlaceholder
                        color: Theme.muted
                        font { pixelSize: 15; family: Theme.fontFamily }
                        opacity: 0.6 * root.prevOpacity
                    }

                    TextInput {
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.RightButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton) {
                                    sharedContextMenu.open(parent)
                                }
                            }
                        }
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
                        font               { pixelSize: 15; family: Theme.fontFamily }
                        verticalAlignment: TextInput.AlignVCenter
                        selectByMouse:     true
                        focus:             true
                        CustomTextCursor {}

                        // En password mode: invisible pero recibe foco; los dots animados de abajo lo reemplazan visualmente
                        opacity:           (passwordMode ? 0 : 1) * root.activeOpacity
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
                            resultsList.registerNavKey()
                            if (filteredItems.length > 0)
                                selectedIndex = selectedIndex <= 0 ? filteredItems.length - 1 : selectedIndex - 1
                        }
                        Keys.onDownPressed: {
                            resultsList.registerNavKey()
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
                                return
                            }

                            // Ctrl+n / Ctrl+j (Navegación Abajo)
                            if ((event.modifiers & Qt.ControlModifier) && (event.key === Qt.Key_N || event.key === Qt.Key_J)) {
                                resultsList.registerNavKey()
                                if (filteredItems.length > 0) {
                                    selectedIndex = selectedIndex >= filteredItems.length - 1 ? 0 : selectedIndex + 1
                                }
                                event.accepted = true
                                return
                            }
                            // Ctrl+p / Ctrl+k (Navegación Arriba)
                            if ((event.modifiers & Qt.ControlModifier) && (event.key === Qt.Key_P || event.key === Qt.Key_K)) {
                                resultsList.registerNavKey()
                                if (filteredItems.length > 0) {
                                    selectedIndex = selectedIndex <= 0 ? filteredItems.length - 1 : selectedIndex - 1
                                }
                                event.accepted = true
                                return
                            }
                            // Ctrl+w (Borrar palabra anterior)
                            if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_W) {
                                var txt = searchInput.text
                                var cursor = searchInput.cursorPosition
                                if (cursor > 0) {
                                    var i = cursor - 1
                                    while (i >= 0 && txt.charAt(i) === ' ') {
                                        i--
                                    }
                                    while (i >= 0 && txt.charAt(i) !== ' ') {
                                        i--
                                    }
                                    var startOfWord = i + 1
                                    searchInput.text = txt.substring(0, startOfWord) + txt.substring(cursor)
                                    searchInput.cursorPosition = startOfWord
                                }
                                event.accepted = true
                                return
                            }
                            // Ctrl+u (Borrar línea completa antes del cursor)
                            if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_U) {
                                var txt2 = searchInput.text
                                var cursor2 = searchInput.cursorPosition
                                searchInput.text = txt2.substring(cursor2)
                                searchInput.cursorPosition = 0
                                event.accepted = true
                                return
                            }
                            // Ctrl+a (Inicio de línea de texto)
                            if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_A) {
                                searchInput.cursorPosition = 0
                                event.accepted = true
                                return
                            }
                            // Ctrl+e (Fin de línea de texto)
                            if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_E) {
                                searchInput.cursorPosition = searchInput.text.length
                                event.accepted = true
                                return
                            }
                            // PageUp (Subir customLines)
                            if (event.key === Qt.Key_PageUp) {
                                resultsList.registerNavKey()
                                if (filteredItems.length > 0) {
                                    selectedIndex = Math.max(0, selectedIndex - customLines)
                                }
                                event.accepted = true
                                return
                            }
                            // PageDown (Bajar customLines)
                            if (event.key === Qt.Key_PageDown) {
                                resultsList.registerNavKey()
                                if (filteredItems.length > 0) {
                                    selectedIndex = Math.min(filteredItems.length - 1, selectedIndex + customLines)
                                }
                                event.accepted = true
                                return
                            }
                            // Home (Primer elemento)
                            if (event.key === Qt.Key_Home && !(event.modifiers & Qt.ControlModifier)) {
                                resultsList.registerNavKey()
                                if (filteredItems.length > 0) {
                                    selectedIndex = 0
                                    event.accepted = true
                                }
                                return
                            }
                            // End (Último elemento)
                            if (event.key === Qt.Key_End && !(event.modifiers & Qt.ControlModifier)) {
                                resultsList.registerNavKey()
                                if (filteredItems.length > 0) {
                                    selectedIndex = filteredItems.length - 1
                                    event.accepted = true
                                }
                                return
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
                        opacity: root.activeOpacity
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

                                    Component.onCompleted: {
                                        if (isNew) {
                                            if (GamemodeService.gamemodeActive) pwdDot.scale = 1
                                            else pwdDotAnim.start()
                                        }
                                    }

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
                            Behavior on opacity {
                                enabled: Theme.animationsEnabled
                                 NumberAnimation { duration: 160 } }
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
                    opacity: root.activeOpacity
                }

                Text {
                    id: prevMesgLabel
                    visible: prevMesgText !== ""
                    anchors {
                        top:         searchRow.bottom
                        left:        parent.left;  leftMargin:  20
                        right:       parent.right; rightMargin: 20
                    }
                    height: card.mesgH
                    verticalAlignment: Text.AlignVCenter
                    text:  prevMesgText
                    color: Theme.muted
                    font  { pixelSize: 12; family: Theme.fontFamily }
                    elide: Text.ElideRight
                    textFormat: customMarkup ? Text.RichText : Text.PlainText
                    opacity: root.prevOpacity
                }

                // ── Separador ──────────────────────────────────────────────
                Rectangle {
                    id: separator
                    visible: filteredItems.length > 0 && root.showSeparator
                    opacity: (filteredItems.length > 0 && root.showSeparator) ? 1 : 0
                    anchors {
                        top:         mesgLabel.visible ? mesgLabel.bottom : searchRow.bottom
                        left:        parent.left;  leftMargin:  16
                        right:       parent.right; rightMargin: 16
                    }
                    height: 1
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation,
                                   Theme.text.hsvValue, 0.10)
                }

                // ── Lista de resultados previa (cross-fade) ──────────────────
                ClippingRectangle {
                    id: prevResultsClipping
                    visible: prevItems.length > 0
                    radius: 0
                    color: "transparent"
                    opacity: root.prevOpacity
                    enabled: false

                    anchors {
                        top:          mesgLabel.visible ? mesgLabel.bottom : searchRow.bottom
                        topMargin:    4
                        left:         parent.left;      leftMargin:   8
                        right:        parent.right;     rightMargin:  8
                        bottom:       parent.bottom;    bottomMargin: 4
                    }

                    ListView {
                        id: prevResultsList
                        anchors.fill: parent
                        clip:    true
                        model:   prevItems
                        interactive: false

                        ScrollBar.vertical: CustomScrollBar {
                            id: prevResultsSb
                            thickness: 3
                            gap: 3
                            thumbOpacity: 0.65
                            interactive: false
                            suppressed: !root._scrollbarReady
                        }

                        delegate: Rectangle {
                            required property var modelData
                            required property int index

                            readonly property bool isSel:    false
                            readonly property bool isMarked: false
                            readonly property bool isImage:  modelData.isImage === true

                            width:  prevResultsList.width - prevResultsSb.reservedSpace
                            height: isImage ? card.rowImageH : card.itemH
                            radius: 10
                            color:  "transparent"

                            Image {
                                id: rowIconPrev
                                visible: iconsInRows && !isImage && (modelData.icon || "") !== ""
                                anchors {
                                    left:           parent.left;  leftMargin: 16
                                    verticalCenter: parent.verticalCenter
                                }
                                width:  visible ? 18 : 0
                                height: 18
                                source: visible ? (modelData.icon.indexOf("/") === 0 || modelData.icon.indexOf("file://") === 0 ? (modelData.icon.indexOf("file://") === 0 ? modelData.icon : "file://" + modelData.icon) : Theme.iconsPath + modelData.icon) : ""
                                sourceSize: Qt.size(18, 18)
                                fillMode:   Image.PreserveAspectFit
                                layer.enabled: Boolean(modelData.iconColor)
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: modelData.iconColor ? modelData.iconColor : "transparent"
                                }
                            }

                            ClippingRectangle {
                                visible: isImage
                                anchors.centerIn: parent
                                width:  240
                                height: 112
                                radius: 8
                                color:  Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.5)

                                Image {
                                    anchors.fill: parent
                                    source:       isImage ? "file://" + modelData.imgPath : ""
                                    fillMode:     Image.PreserveAspectCrop
                                }
                            }

                            Text {
                                visible: !isImage
                                anchors {
                                    left:  parent.left
                                    leftMargin: rowIconPrev.visible ? 44 : 16
                                    right: parent.right; rightMargin: 16
                                    verticalCenter: parent.verticalCenter
                                }
                                text:  modelData.display || ""
                                color: Theme.text
                                font  { pixelSize: 14; family: Theme.fontFamily }
                                elide: Text.ElideRight
                                textFormat: customMarkup ? Text.RichText : Text.PlainText
                            }
                        }
                    }
                }

                // ── Lista de resultados ────────────────────────────────────
                // ── Lista de resultados ────────────────────────────────────
                ClippingRectangle {
                    id: resultsClipping
                    visible: filteredItems.length > 0
                    radius: 0
                    color: "transparent"
                    opacity: root.activeOpacity

                    anchors {
                        top:          mesgLabel.visible ? mesgLabel.bottom : searchRow.bottom
                        topMargin:    8
                        left:         parent.left;      leftMargin:   8
                        right:        parent.right;     rightMargin:  8
                        bottom:       parent.bottom;    bottomMargin: 8
                    }

                    Rectangle {
                        id: hlRect
                        readonly property int curIdx: resultsList.currentIndex
                        readonly property real itemTop: curIdx >= 0 && typeof resultsList.getItemTop === "function" ? resultsList.getItemTop(curIdx) : 0
                        readonly property real itemH: curIdx >= 0 && typeof resultsList.getItemHeight === "function" ? resultsList.getItemHeight(curIdx) : card.itemH
                        readonly property real targetH: itemH
                        readonly property real maxTargetY: Math.max(0, resultsClipping.height - targetH)
                        readonly property real targetY: Math.max(0, Math.min(maxTargetY, itemTop - resultsList.targetContentY))
                        readonly property real targetW: resultsList.width - resultsSb.reservedSpace

                        readonly property real distY: Math.abs(targetY - y)
                        readonly property real maxAnimatedDist: card.itemH * 8
                        readonly property bool isInstantJump: distY > maxAnimatedDist || resultsList._isWrapJump
                        readonly property real effectiveSpring: 8.5 + Math.min(1.0, (distY || 0) / 320) * 2.5
                        readonly property real effectiveDamping: 0.65 + Math.min(1.0, (distY || 0) / 320) * 0.08
                        readonly property bool isAtBottom: resultsList.count > 0 && curIdx >= 0 && (targetY + targetH >= Math.floor(resultsClipping.height - 4))
                        readonly property real baseRadius: root.effectiveHighlightRadius
                        readonly property real targetBottomRadius: (isAtBottom && baseRadius < root.effectiveExpandedRadius)
                            ? root.effectiveExpandedRadius
                            : baseRadius
                        property real currentBottomRadius: targetBottomRadius

                        y: targetY
                        width: targetW
                        height: targetH
                        topLeftRadius: baseRadius
                        topRightRadius: baseRadius
                        bottomLeftRadius: currentBottomRadius
                        bottomRightRadius: currentBottomRadius
                        color: Qt.hsva(Theme.accent.hsvHue,
                                       Math.min(1, Theme.accent.hsvSaturation),
                                       Math.min(1, Theme.accent.hsvValue), 0.18)
                        visible: resultsList.count > 0 && curIdx >= 0

                        Behavior on y {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !resultsList._modelResetting && !hlRect.isInstantJump
                            SpringAnimation {
                                spring: (hlRect.effectiveSpring !== undefined && !isNaN(hlRect.effectiveSpring)) ? hlRect.effectiveSpring : 8.5
                                damping: (hlRect.effectiveDamping !== undefined && !isNaN(hlRect.effectiveDamping)) ? hlRect.effectiveDamping : 0.65
                                mass: 0.75
                                epsilon: 0.50
                            }
                        }
                        Behavior on height {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !resultsList._modelResetting && !hlRect.isInstantJump
                            SpringAnimation {
                                spring: 8.5
                                damping: 0.65
                                mass: 0.75
                                epsilon: 0.50
                            }
                        }
                        Behavior on width {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !resultsList._modelResetting && !hlRect.isInstantJump
                            SpringAnimation {
                                spring: 8.5
                                damping: 0.65
                                mass: 0.75
                                epsilon: 0.50
                            }
                        }
                        Behavior on currentBottomRadius {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !resultsList._modelResetting && !hlRect.isInstantJump
                            SpringAnimation {
                                spring: 12.0
                                damping: 0.70
                                mass: 0.60
                                epsilon: 0.25
                            }
                        }

                        Rectangle {
                            visible: root.showHighlightIndicator
                            width: 3; height: 22
                            radius: Math.min(2, root.effectiveHighlightRadius)
                            color: Theme.accent
                            anchors {
                                left: parent.left
                                leftMargin: Math.round(3 + Math.max(0, root.effectiveHighlightRadius - 6) * 0.25)
                                verticalCenter: parent.verticalCenter
                            }
                        }
                    }

                    ListView {
                        id: resultsList
                        anchors.fill: parent
                        clip:    true
                        reuseItems: true

                        model:        filteredItems
                        currentIndex: selectedIndex
                        interactive:  false
                        highlight: null
                        highlightFollowsCurrentItem: false

                        property real targetContentY: 0
                        property int  _prevIndex: 0
                        property bool _isWrapJump: false
                        property bool _modelResetting: false
                        property bool _rapidScrolling: false
                        property real _lastWheelTime: 0
                        property int  _wheelBurstCount: 0
                        property real lastGlobalX: -1
                        property real lastGlobalY: -1
                        property bool mouseNavActive: false

                        function handleItemHover(idx, mouse, mouseAreaItem) {
                            if (idx < 0 || idx >= resultsList.count) return
                            var pt = mouseAreaItem.mapToItem(null, mouse.x, mouse.y)
                            if (lastGlobalX < 0 || lastGlobalY < 0) {
                                lastGlobalX = pt.x
                                lastGlobalY = pt.y
                                return
                            }
                            var dx = Math.abs(pt.x - lastGlobalX)
                            var dy = Math.abs(pt.y - lastGlobalY)
                            if (dx > 3 || dy > 3) {
                                lastGlobalX = pt.x
                                lastGlobalY = pt.y
                                mouseNavActive = true
                                selectedIndex = idx
                            }
                        }

                        function registerNavKey() {
                            resultsList.mouseNavActive = false
                            const now = Date.now()
                            const dt = now - resultsList._lastWheelTime
                            resultsList._lastWheelTime = now
                            if (dt < 90) {
                                resultsList._wheelBurstCount++
                                if (resultsList._wheelBurstCount >= 3) {
                                    resultsList._rapidScrolling = true
                                    rapidScrollTimer.restart()
                                }
                            } else {
                                resultsList._wheelBurstCount = 0
                            }
                        }

                        function getItemTop(idx) {
                            var top = 0
                            for (var i = 0; i < idx && i < filteredItems.length; i++) {
                                top += filteredItems[i].isImage ? card.rowImageH : card.itemH
                            }
                            return top
                        }

                        function getItemHeight(idx) {
                            if (idx >= 0 && idx < filteredItems.length) {
                                return filteredItems[idx].isImage ? card.rowImageH : card.itemH
                            }
                            return card.itemH
                        }

                        function getItemIndexAt(absY) {
                            if (resultsList.count <= 0) return -1
                            var top = 0
                            for (var i = 0; i < resultsList.count; i++) {
                                var h = getItemHeight(i)
                                if (absY >= top && absY < top + h) return i
                                top += h
                            }
                            return Math.max(0, resultsList.count - 1)
                        }

                        function ensureIndexVisible(idx, immediate) {
                            if (count <= 0 || idx < 0) {
                                targetContentY = 0
                                if (immediate) contentY = 0
                                return
                            }
                            const itemTop = getItemTop(idx)
                            const itemH = getItemHeight(idx)
                            const itemBottom = itemTop + itemH
                            const viewH = resultsList.height
                            const maxScroll = Math.max(0, resultsList.contentHeight - viewH)

                            var newY = targetContentY
                            if (itemBottom > targetContentY + viewH) {
                                newY = itemBottom - viewH
                            } else if (itemTop < targetContentY) {
                                newY = itemTop
                            }
                            newY = Math.max(0, Math.min(maxScroll, newY))

                            targetContentY = newY
                            if (immediate || !Theme.animationsEnabled || _isWrapJump) {
                                contentY = newY
                            } else {
                                contentY = newY
                            }
                        }

                        onCurrentIndexChanged: {
                            if (count > 2 && Math.abs(currentIndex - _prevIndex) >= count - 1) {
                                _isWrapJump = true
                                ensureIndexVisible(currentIndex, true)
                                Qt.callLater(() => { _isWrapJump = false })
                            } else {
                                ensureIndexVisible(currentIndex, false)
                            }
                            _prevIndex = currentIndex
                        }
                        onModelChanged: {
                            _modelResetting = true
                            _prevIndex = 0
                            targetContentY = 0
                            contentY = 0
                            Qt.callLater(() => { _modelResetting = false })
                        }

                        Behavior on contentY {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !resultsList._modelResetting && !resultsList._isWrapJump
                            SpringAnimation {
                                spring: resultsList._rapidScrolling ? 18.0 : 9.5
                                damping: resultsList._rapidScrolling ? 0.85 : 0.70
                                mass: 0.65
                                epsilon: 0.50
                            }
                        }

                        Timer {
                            id: rapidScrollTimer
                            interval: 100
                            onTriggered: {
                                resultsList._rapidScrolling = false
                                resultsList._wheelBurstCount = 0
                            }
                        }

                        ScrollBar.vertical: CustomScrollBar {
                            id: resultsSb
                            thickness: 3
                            gap: 3
                            thumbOpacity: 0.65
                            interactive: false
                            suppressed: !root._scrollbarReady
                        }

                        MouseArea {
                            anchors.fill:            parent
                            propagateComposedEvents: true
                            onWheel: wheel => {
                                const now = Date.now()
                                const dt = now - resultsList._lastWheelTime
                                resultsList._lastWheelTime = now

                                if (dt < 45) {
                                    resultsList._wheelBurstCount++
                                    if (resultsList._wheelBurstCount >= 4) {
                                        resultsList._rapidScrolling = true
                                        rapidScrollTimer.restart()
                                    }
                                } else {
                                    resultsList._wheelBurstCount = 0
                                    resultsList._rapidScrolling = false
                                }

                                if (resultsList.count <= 0) return

                                if (wheel.angleDelta.y !== 0) {
                                    const viewH = resultsList.height
                                    const maxScroll = Math.max(0, resultsList.contentHeight - viewH)
                                    const curIdx = selectedIndex

                                    const cursorY = Math.max(0, Math.min(resultsList.height - 1, wheel.y))
                                    var pt = resultsList.mapToItem(null, wheel.x, wheel.y)
                                    resultsList.lastGlobalX = pt.x
                                    resultsList.lastGlobalY = pt.y
                                    resultsList.mouseNavActive = true

                                    if (maxScroll > 0) {
                                        const defaultH = card.itemH
                                        const steps = Math.max(1, Math.round(Math.abs(wheel.angleDelta.y) / 120))
                                        const scrollDelta = steps * defaultH

                                        if (wheel.angleDelta.y < 0) {
                                            const oldTarget = resultsList.targetContentY
                                            const newTarget = Math.min(maxScroll, oldTarget + scrollDelta)
                                            if (newTarget !== oldTarget) {
                                                resultsList.targetContentY = newTarget
                                                resultsList.contentY = newTarget
                                                selectedIndex = resultsList.getItemIndexAt(newTarget + cursorY)
                                            } else {
                                                selectedIndex = Math.min(resultsList.count - 1, curIdx + 1)
                                            }
                                        } else {
                                            const oldTarget = resultsList.targetContentY
                                            const newTarget = Math.max(0, oldTarget - scrollDelta)
                                            if (newTarget !== oldTarget) {
                                                resultsList.targetContentY = newTarget
                                                resultsList.contentY = newTarget
                                                selectedIndex = resultsList.getItemIndexAt(newTarget + cursorY)
                                            } else {
                                                selectedIndex = Math.max(0, curIdx - 1)
                                            }
                                        }
                                    } else {
                                        if (wheel.angleDelta.y < 0) {
                                            selectedIndex = curIdx >= resultsList.count - 1 ? 0 : curIdx + 1
                                        } else {
                                            selectedIndex = curIdx <= 0 ? resultsList.count - 1 : curIdx - 1
                                        }
                                    }
                                }
                            }
                            onClicked: mouse => mouse.accepted = false
                        }

                        delegate: Rectangle {
                            required property var modelData
                            required property int index

                            readonly property bool isSel:    index === selectedIndex
                            readonly property bool isMarked: multiSelect && selectedValues.indexOf(modelData.value) !== -1
                            readonly property bool isImage:  modelData.isImage === true
                            readonly property color highlightColor: modelData.iconColor ? modelData.iconColor : Theme.accent
                            readonly property bool shouldColorizeIcon: Boolean(modelData.iconColor) || isSel

                            readonly property bool isLastItem: index === resultsList.count - 1

                            width:  resultsList.width - resultsSb.reservedSpace
                            height: isImage ? card.rowImageH : card.itemH
                            topLeftRadius: root.effectiveHighlightRadius
                            topRightRadius: root.effectiveHighlightRadius
                            bottomLeftRadius: (isLastItem && root.effectiveHighlightRadius < root.effectiveExpandedRadius)
                                ? root.effectiveExpandedRadius
                                : root.effectiveHighlightRadius
                            bottomRightRadius: (isLastItem && root.effectiveHighlightRadius < root.effectiveExpandedRadius)
                                ? root.effectiveExpandedRadius
                                : root.effectiveHighlightRadius

                            color: (!isSel && resultsList.mouseNavActive && rowHov.containsMouse)
                                  ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation,
                                            Theme.text.hsvValue, 0.07)
                                  : "transparent"
                            Behavior on color {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 100 } }

                            HoverHandler { id: rowHov }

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
                                source: visible ? (modelData.icon.indexOf("/") === 0 || modelData.icon.indexOf("file://") === 0 ? (modelData.icon.indexOf("file://") === 0 ? modelData.icon : "file://" + modelData.icon) : Theme.iconsPath + modelData.icon) : ""
                                sourceSize: Qt.size(18, 18)
                                fillMode:   Image.PreserveAspectFit
                                smooth:     true
                                mipmap:     true
                                layer.enabled: shouldColorizeIcon
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: highlightColor
                                }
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

                                Behavior on width {
                                    enabled: Theme.animationsEnabled
                                    SpringAnimation {
                                        spring: 8.0
                                        damping: 0.88
                                        mass: 0.45
                                        epsilon: 0.25
                                    }
                                }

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

                            // Contenedor del texto principal con soporte de Marquee
                            Item {
                                id: textClipItem
                                visible: !isImage
                                clip: true
                                anchors {
                                    left:  parent.left
                                    leftMargin: rowIcon.visible ? 44 : 16
                                    right: parent.right; rightMargin: isMarked ? 30 : 16
                                    verticalCenter: parent.verticalCenter
                                }
                                height: textA.implicitHeight

                                readonly property bool overflows: textA.implicitWidth > textClipItem.width
                                readonly property real gap: 32
                                readonly property real stride: textA.implicitWidth + gap
                                property real offset: 0

                                SequentialAnimation on offset {
                                    running: textClipItem.overflows && isSel && Theme.animationsEnabled
                                    loops: Animation.Infinite
                                    PauseAnimation { duration: 1500 }
                                    NumberAnimation {
                                        from: 0; to: -textClipItem.stride
                                        duration: textClipItem.stride * 12
                                        easing.type: Easing.Linear
                                    }
                                }

                                readonly property bool isSelected: isSel
                                onIsSelectedChanged: {
                                    if (!isSelected) {
                                        offset = 0
                                    }
                                }

                                onWidthChanged: offset = 0
                                onOverflowsChanged: offset = 0

                                Text {
                                    id: textA
                                    x: textClipItem.offset
                                    text: modelData.display || ""
                                    color: isSel ? highlightColor : Theme.text
                                    font { pixelSize: 14; family: Theme.fontFamily }
                                    textFormat: customMarkup ? Text.RichText : Text.PlainText
                                    elide: (textClipItem.overflows && isSel) ? Text.ElideNone : Text.ElideRight
                                    width: (textClipItem.overflows && isSel) ? undefined : parent.width

                                    Behavior on color {
                                        enabled: Theme.animationsEnabled
                                        ColorAnimation { duration: 100 }
                                    }
                                }

                                Text {
                                    x: textClipItem.offset + textClipItem.stride
                                    visible: textClipItem.overflows && isSel
                                    text: textA.text
                                    color: textA.color
                                    font: textA.font
                                    textFormat: textA.textFormat
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape:  Qt.PointingHandCursor
                                hoverEnabled: true
                                onPositionChanged: (mouse) => resultsList.handleItemHover(index, mouse, this)
                                onClicked: {
                                    selectedIndex = index
                                    launchSelected()
                                }
                            }
                        }
                    }

                    // ── Degradados sutiles en bordes superior/inferior ───────────
                    Rectangle {
                        id: topEdgeFade
                        visible: resultsClipping.visible && resultsList.contentHeight > resultsList.height
                        anchors {
                            top: resultsClipping.top
                            left: resultsClipping.left
                            right: resultsClipping.right
                        }
                        height: 14
                        z: 10
                        opacity: Math.max(0, Math.min(1.0, resultsList.contentY / 14))
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: card.color }
                            GradientStop { position: 1.0; color: "transparent" }
                        }
                        Behavior on opacity {
                            enabled: Theme.animationsEnabled
                            NumberAnimation { duration: 120 }
                        }
                    }

                    Rectangle {
                        id: bottomEdgeFade
                        readonly property real maxScroll: Math.max(0, resultsList.contentHeight - resultsList.height)
                        visible: resultsClipping.visible && resultsList.contentHeight > resultsList.height
                        anchors {
                            bottom: resultsClipping.bottom
                            left: resultsClipping.left
                            right: resultsClipping.right
                        }
                        height: 14
                        z: 10
                        opacity: Math.max(0, Math.min(1.0, (maxScroll - resultsList.contentY) / 14))
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: "transparent" }
                            GradientStop { position: 1.0; color: card.color }
                        }
                        Behavior on opacity {
                            enabled: Theme.animationsEnabled
                            NumberAnimation { duration: 120 }
                        }
                    }
                }
            }
        }
    }
    
    // ── Recepción de actualización dinámica vía IPC (Cross-Fade) ─────────────
    IpcHandler {
        target: "custom-launcher"
        function refresh(jsonData: string) {
            var data = JSON.parse(jsonData);

            var focused = root.resolveFocusedScreen();
            if (root.isDifferentMonitor(focused)) {
                root.migrateToMonitor(focused);
            }

            root._scrollbarReady = false;
            scrollbarCooldownTimer.restart();

            // 1. Capturar el estado actual como "previo"
            prevItems = filteredItems
            prevPlaceholder = placeholder
            prevIcon = customIcon
            prevMesgText = mesgText

            // Deshabilitar animaciones temporalmente para setear los estados iniciales al instante
            prevAnim.enabled = false
            prevOpacity = 1.0
            prevAnim.enabled = true

            activeAnim.enabled = false
            activeOpacity = 0.0
            activeAnim.enabled = true

            // 2. Iniciar transiciones
            prevOpacity = 0.0 // Desvanece el previo de 1.0 a 0.0

            isFadingOut = true
            fadeOutTimer.pendingData = data
            fadeOutTimer.start()
        }
    }

    Timer {
        id: fadeOutTimer
        interval: 150
        repeat: false
        property var pendingData: null
        onTriggered: {
            // Limpiar estado previo
            prevItems = []
            prevPlaceholder = ""
            prevIcon = ""
            prevMesgText = ""

            // Limpiar estado activo
            allItems = []
            filteredItems = []
            _rawLines = []
            selectedValues = []
            selectedIndex = 0
            searchInput.text = ""

            // Aplicar configuración nueva
            applyConfigData(pendingData)
            isFadingOut = false
        }
    }

    function calculateResultsHeight() {
        var items = filteredItems
        if (items.length === 0) return 0
        var n = Math.min(items.length, customLines)
        var h = 0
        for (var i = 0; i < n; i++) {
            h += items[i].isImage ? 132 : 44
        }
        return h + 16
    }

    onFilteredItemsChanged: {
        if (listLoadComplete && !isFadingOut) {
            resultsHeight = calculateResultsHeight()
        }
    }

    onListLoadCompleteChanged: {
        if (listLoadComplete && !isFadingOut) {
            resultsHeight = calculateResultsHeight()
        }
    }

    function applyConfigData(data) {
        listLoadComplete = false

        // Load values (using defaults if omitted in data)
        placeholder = data.CUSTOM_PLACEHOLDER !== undefined ? data.CUSTOM_PLACEHOLDER : "Selecciona una opción..."
        customIcon = data.CUSTOM_ICON !== undefined ? data.CUSTOM_ICON : ""
        customListCmd = data.CUSTOM_LIST_CMD !== undefined ? data.CUSTOM_LIST_CMD : ""
        customExecCmd = data.CUSTOM_EXEC_CMD !== undefined ? data.CUSTOM_EXEC_CMD : ""
        execSearchCmd = data.CUSTOM_EXEC_SEARCH_CMD !== undefined ? data.CUSTOM_EXEC_SEARCH_CMD : ""
        initialQuery = data.CUSTOM_INITIAL_QUERY !== undefined ? data.CUSTOM_INITIAL_QUERY : ""
        mesgText = data.CUSTOM_MESG !== undefined ? data.CUSTOM_MESG : ""
        displaySep = data.displaySep !== undefined ? data.displaySep : (data.CUSTOM_DISPLAY_SEP !== undefined && data.CUSTOM_DISPLAY_SEP !== "" ? data.CUSTOM_DISPLAY_SEP : "|||")
        outputSep = data.CUSTOM_OUTPUT_SEP !== undefined ? data.CUSTOM_OUTPUT_SEP : "\n"

        // Formato
        var rawFormat = (data.CUSTOM_FORMAT !== undefined ? data.CUSTOM_FORMAT : "s").trim()
        if (rawFormat.charAt(0) === "f") {
            customFormat = "f"
            selectedIndex = -1
            var numStr = rawFormat.substring(1)
            var num = numStr === "" ? 1 : parseInt(numStr, 10)
            argPosition = (isNaN(num) || num < 1) ? 1 : num
        } else {
            customFormat = rawFormat
            argPosition = 1
        }

        // Booleans
        passwordMode = envBool(data.CUSTOM_PASSWORD)
        noMatchExec = envBool(data.CUSTOM_NO_MATCH_EXEC)
        autoSelect = envBool(data.CUSTOM_AUTO_SELECT)
        tokenize = envBool(data.CUSTOM_TOKENIZE)
        multiSelect = envBool(data.CUSTOM_MULTI_SELECT)
        iconsInRows = envBool(data.CUSTOM_ICONS_IN_ROWS)
        imagesInRows = envBool(data.CUSTOM_IMAGES_IN_ROWS)
        iconsColorize = envBool(data.CUSTOM_ICONS_COLORIZE)
        customMarkup = envBool(data.CUSTOM_MARKUP)
        closeOnExec = envBool(data.CUSTOM_CLOSE_ON_EXEC !== undefined ? data.CUSTOM_CLOSE_ON_EXEC : "1")

        // Numbers/Limits
        customLines = 8
        if (data.CUSTOM_LINES !== undefined) {
            var n = parseInt(String(data.CUSTOM_LINES).trim(), 10)
            if (!isNaN(n) && n >= 1) customLines = n
        }

        itemSep = "\n"
        if (data.CUSTOM_SEP !== undefined && data.CUSTOM_SEP !== "") {
            var sep = String(data.CUSTOM_SEP)
            if (sep === "\\0" || sep.toUpperCase() === "NUL") itemSep = "\0"
            else itemSep = sep
        }

        debounceMs = 0
        if (data.CUSTOM_DEBOUNCE_MS !== undefined) {
            var n2 = parseInt(String(data.CUSTOM_DEBOUNCE_MS).trim(), 10)
            if (!isNaN(n2) && n2 >= 0) debounceMs = n2
        }

        matchMode = "substring"
        if (data.CUSTOM_MATCH !== undefined) {
            var v = String(data.CUSTOM_MATCH).trim().toLowerCase()
            if (v === "substring" || v === "prefix" || v === "fuzzy") matchMode = v
        }

        customWidth = 560
        if (data.CUSTOM_WIDTH !== undefined) {
            var n3 = parseInt(String(data.CUSTOM_WIDTH).trim(), 10)
            if (!isNaN(n3) && n3 >= 100) customWidth = n3
        }

        customAnchor = "center"
        if (data.CUSTOM_ANCHOR !== undefined) {
            var v2 = String(data.CUSTOM_ANCHOR).trim().toLowerCase()
            if (v2 === "top" || v2 === "center" || v2 === "bottom") customAnchor = v2
        }

        marginTop = 80
        if (data.CUSTOM_MARGIN_TOP !== undefined) {
            var n4 = parseInt(String(data.CUSTOM_MARGIN_TOP).trim(), 10)
            if (!isNaN(n4) && n4 >= 0) marginTop = n4
        }

        marginBottom = 80
        if (data.CUSTOM_MARGIN_BOTTOM !== undefined) {
            var n5 = parseInt(String(data.CUSTOM_MARGIN_BOTTOM).trim(), 10)
            if (!isNaN(n5) && n5 >= 0) marginBottom = n5
        }

        // Keys Custom
        var keys = {}
        for (var i = 1; i <= 9; i++) {
            var val = data["CUSTOM_KEY_CUSTOM_" + i]
            if (val && val !== "") {
                keys[i] = val
            }
        }
        keyCustom = keys

        // Apply initialQuery to searchInput if present
        if (initialQuery !== "") {
            searchInput.text = initialQuery
            searchInput.cursorPosition = initialQuery.length
        }

        // Restart List Loading or Search
        if (execSearchCmd !== "") {
            listProc.running = false
            Qt.callLater(function() { filterItems(searchInput.text) })
        } else {
            listProc.running = false
            listProc.command = ["/bin/sh", "-c",
                "_f=$(mktemp \"" + _xdgDir + "/qs-list-XXXXXX.sh\"); " +
                "printf '%s' \"$0\" > \"$_f\"; sh \"$_f\"; rm -f \"$_f\"", customListCmd]
            Qt.callLater(function() { listProc.running = true })
        }

        // Focus back to input
        searchInput.forceActiveFocus()
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
