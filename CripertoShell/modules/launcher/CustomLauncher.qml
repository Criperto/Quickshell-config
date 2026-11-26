// CustomLauncher.qml ─── Lanzador genérico residente tipo rofi -dmenu para Quickshell
import CripertoShell 1.0
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

Scope {
    id: root

    property var sharedShell: null
    readonly property string ownerId: "custom"
    readonly property var shell: root.sharedShell ? root.sharedShell : localShellLoader.item
    readonly property bool _ownsShell: Boolean(root.shell && root.shell.activeOwnerId === root.ownerId)
    property bool _sessionOpen: false
    property int  _loadSeq: 0
    property bool _holdingBodyHeight: false
    property int  _heldBodyHeight: 0
    property bool _heldExpanded: false
    property real _bodyOpacity: 1.0
    property bool _fadingOut: false

    Timer {
        id: holdBodyHeightTimer
        interval: 280
        repeat: false
        onTriggered: root._holdingBodyHeight = false
    }

    Behavior on _bodyOpacity {
        id: bodyFadeAnim
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 150 }
    }

    Loader {
        id: localShellLoader
        active: !root.sharedShell
        sourceComponent: LauncherCardShell {
            layerNamespace: root.effectiveBgOpacity < 0.50 ? "qsf-custom-launcher" : "qs-custom-launcher"
        }
    }

    property bool standaloneMode: false
    property bool _destroyed: false
    property bool _socketArmed: false

    // Overrides opcionales de apariencia (ej. modo standalone antes de que AppService cargue .conf)
    property real confBgOpacity: AppService.effectiveBgOpacity
    property int  confCompactRadius: AppService.effectiveCompactRadius
    property int  confExpandedRadius: AppService.effectiveExpandedRadius
    property int  confHighlightRadius: AppService.effectiveHighlightRadius
    property bool confShowSeparator: AppService.show_separator
    property bool confShowHighlightIndicator: AppService.show_highlight_indicator
    property bool confAdaptiveHighlightContrast: AppService.adaptive_highlight_contrast
    property bool confHighContrastHighlight: AppService.high_contrast_highlight

    signal aboutToOpen()
    signal closedDone()

    readonly property bool active: Boolean(root.shell && root.shell.active && root._ownsShell)
    readonly property bool _windowVisible: Boolean(root.shell && root.shell.windowVisible && (root._ownsShell || root._fadingOut))

    readonly property string _xdgDir: Quickshell.env("XDG_RUNTIME_DIR") || "/dev/shm"
    readonly property string socketPath: _xdgDir + "/qs-custom-launcher.sock"
    property var _waitSockets: []

    // Estado global
    property var    allItems:        []
    property var    filteredItems:   []
    property int    selectedIndex:   0
    property string placeholder:     "Selecciona una opción..."
    property string customIcon:      ""
    property string customFormat:    "s"
    property int    argPosition:     1
    property string customListCmd:   ""
    property string customExecCmd:   ""
    property string customCwd:       ""
    property var    prevItems:       []
    property string prevPlaceholder: ""
    property string prevIcon:        ""
    property string prevMesgText:    ""
    property real   activeOpacity:   1.0
    Behavior on activeOpacity {
        id: activeAnim
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 150 }
    }
    property real   prevOpacity:     0.0
    Behavior on prevOpacity {
        id: prevAnim
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 150 }
    }
    property int    resultsHeight:   0
    property bool   isFadingOut:     false

    onResultsHeightChanged: {
        if (resultsHeight > 0 && shell && !shell.scrollbarReady) {
            shell.restartScrollbarCooldown();
        }
    }

    // Fase 1
    property int    customLines:      8
    property string initialQuery:     ""
    property bool   passwordMode:     false
    property string mesgText:         ""
    property bool   noMatchExec:      false
    property string displaySep:       "|||"
    property string itemSep:          "\n"
    property bool   autoSelect:       false
    property bool   listLoadComplete: false
    property bool   closeOnExec:      true

    // Fase 2
    property int    debounceMs:       0
    property string execSearchCmd:    ""
    property bool   tokenize:         false
    property string matchMode:        "substring"

    // Fase 3
    property bool   multiSelect:      false
    property string outputSep:        "\n"
    property var    selectedValues:   []
    property var    keyCustom:        ({})
    property bool   iconsInRows:      false
    property bool   imagesInRows:     false
    property bool   iconsColorize:    false

    // Fase 4
    property int    customWidth:      560
    property string customAnchor:     "center"
    property int    marginTop:        80
    property int    marginBottom:     80
    property bool   customMarkup:     false

    // Fase 5
    property bool   ignoreAccents:    true

    // Overrides puntuales por invocación (-2 / -1 = sin override)
    property real   _overrideBgOpacity: -1
    property int    _overrideCompactRadius: -2
    property int    _overrideExpandedRadius: -2
    property int    _overrideHighlightRadius: -2
    property int    _overrideShowSeparator: -1
    property int    _overrideShowHighlightIndicator: -1
    property int    _overrideAdaptiveHighlightContrast: -1
    property int    _overrideHighContrastHighlight: -1

    readonly property real effectiveBgOpacity: {
        if (GamemodeService.gamemodeActive) return 1.0;
        return _overrideBgOpacity >= 0 ? _overrideBgOpacity : confBgOpacity;
    }

    readonly property int effectiveCompactRadius: {
        var val = _overrideCompactRadius >= -1 ? _overrideCompactRadius : confCompactRadius;
        if (val === -1) return HyprlandConfig.rounding;
        return Math.max(0, val);
    }

    readonly property int effectiveExpandedRadius: {
        var val = _overrideExpandedRadius >= -1 ? _overrideExpandedRadius : confExpandedRadius;
        if (val === -1) return HyprlandConfig.rounding;
        return Math.max(0, val);
    }

    readonly property int effectiveHighlightRadius: {
        var val = _overrideHighlightRadius >= -1 ? _overrideHighlightRadius : confHighlightRadius;
        if (val === -1) return HyprlandConfig.rounding;
        return Math.max(0, val);
    }

    readonly property bool showSeparator: _overrideShowSeparator >= 0 ? (_overrideShowSeparator === 1) : confShowSeparator
    readonly property bool showHighlightIndicator: _overrideShowHighlightIndicator >= 0 ? (_overrideShowHighlightIndicator === 1) : confShowHighlightIndicator
    readonly property bool adaptiveHighlightContrast: _overrideAdaptiveHighlightContrast >= 0 ? (_overrideAdaptiveHighlightContrast === 1) : confAdaptiveHighlightContrast
    readonly property bool highContrastHighlight: _overrideHighContrastHighlight >= 0 ? (_overrideHighContrastHighlight === 1) : confHighContrastHighlight
    readonly property bool effectiveHighContrast: shell ? shell.effectiveHighContrast : false

    function selectionFgColor(baseColor) {
        return shell ? shell.selectionFgColor(baseColor) : baseColor;
    }

    function cleanText(str) {
        return shell ? shell.cleanText(str, root.ignoreAccents) : "";
    }

    // Líneas crudas para poder reparsear si el protocolo Rofi cambia delimitadores en vivo
    property var _rawLines: []

    function envBool(s) {
        if (s === undefined || s === null) return false;
        if (typeof s === "boolean") return s;
        var v = String(s).trim().toLowerCase();
        return v === "1" || v === "true" || v === "yes" || v === "on";
    }

    function _singleQuote(s) {
        return "'" + String(s).replace(/'/g, "'\\''") + "'";
    }

    function _replyAndClose(sock, line) {
        if (!sock) return;
        if (sock.connected) {
            sock.write(line + "\n");
            sock.flush();
            sock.connected = false;
        }
    }

    function _flushWaitSockets(line) {
        var list = root._waitSockets;
        root._waitSockets = [];
        for (var i = 0; i < list.length; i++) {
            _replyAndClose(list[i], line);
        }
    }

    function parseLine(line) {
        var parts = displaySep !== "" ? line.split(displaySep) : [line];
        var icon = "", iconColor = "", display, value, imgPath = "", isImage = false;
        if (imagesInRows) {
            imgPath = parts[0];
            isImage = imgPath !== "";
            if (parts.length >= 2 && parts[1] !== "") {
                display = parts[1];
            } else {
                var slash = imgPath.lastIndexOf("/");
                display = slash >= 0 ? imgPath.substring(slash + 1) : imgPath;
            }
            value = parts.length >= 3 ? parts.slice(2).join(displaySep) : imgPath;
        } else if (iconsInRows) {
            if (parts.length >= 3) {
                var iconParts = parts[0].split("::");
                icon = iconParts[0];
                iconColor = iconParts.length > 1 ? iconParts[1] : "";
                display = parts[1];
                value = parts.slice(2).join(displaySep);
            } else if (parts.length === 2) {
                var iconParts2 = parts[0].split("::");
                icon = iconParts2[0];
                iconColor = iconParts2.length > 1 ? iconParts2[1] : "";
                display = parts[1];
                value = parts[1];
            } else {
                display = parts[0];
                value = parts[0];
            }
        } else {
            display = parts[0];
            value = parts.length > 1 ? parts.slice(1).join(displaySep) : display;
        }
        return {
            icon: icon,
            iconColor: iconColor,
            display: display,
            cleanDisplay: cleanText(display),
            value: value,
            isImage: isImage,
            imgPath: imgPath
        };
    }

    function parseProtocolHeader(headerContent) {
        var parts = headerContent.split("\u001f");
        if (parts.length < 2) return;
        var option = parts[0].trim();
        var value = parts[1];

        if (option === "prompt") {
            placeholder = value;
        } else if (option === "message") {
            mesgText = value;
        } else if (option === "icon") {
            customIcon = value;
        } else if (option === "display-sep" || option === "delim") {
            displaySep = value;
        } else if (option === "markup-rows") {
            customMarkup = envBool(value);
        } else if (option === "no-custom") {
            noMatchExec = envBool(value);
        } else if (option === "auto-select") {
            autoSelect = envBool(value);
        }
    }

    function pushItem(line) {
        if (!root._sessionOpen || root._destroyed || line === "") return;
        if (line.charCodeAt(0) === 0) {
            parseProtocolHeader(line.substring(1));
            return;
        }
        _rawLines.push(line);
        var it = parseLine(line);
        allItems.push(it);

        if (allItems.length === 16) {
            flushLoadedItems();
            if (root._holdingBodyHeight) {
                root.resultsHeight = root.calculateResultsHeight();
                root._holdingBodyHeight = false;
                holdBodyHeightTimer.stop();
            }
        }
    }

    function flushLoadedItems() {
        allItemsChanged();
        if (execSearchCmd !== "") {
            filteredItems = allItems.slice();
            filteredItemsChanged();
        } else {
            if (shell.searchInput.text.trim() === "") {
                filteredItems = allItems.slice();
                filteredItemsChanged();
            } else {
                filterItems(shell.searchInput.text);
            }
        }
    }

    function reparseAll() {
        if (_rawLines.length === 0) return;
        var newItems = [];
        for (var i = 0; i < _rawLines.length; i++) {
            newItems.push(parseLine(_rawLines[i]));
        }
        allItems = newItems;
        allItemsChanged();
        filteredItems = allItems.slice();
        filteredItemsChanged();
    }

    onImagesInRowsChanged: reparseAll()
    onIconsInRowsChanged:  reparseAll()
    onDisplaySepChanged:   reparseAll()

    // ── Procesos de carga y búsqueda ──────────────────────────────────────────
    Process {
        id: listProc
        property int activeSeq: 0
        running: false
        stdout: SplitParser {
            splitMarker: root.itemSep
            onRead: line => {
                if (!root._sessionOpen || root._destroyed || root.isFadingOut || listProc.activeSeq !== root._loadSeq) return;
                root.pushItem(line);
            }
        }
        onRunningChanged: {
            if (!running) {
                if (!root._sessionOpen || root._destroyed || root.isFadingOut || listProc.activeSeq !== root._loadSeq) return;
                root.flushLoadedItems();
                root.listLoadComplete = true;
                root.resultsHeight = root.calculateResultsHeight();
                root._holdingBodyHeight = false;
                holdBodyHeightTimer.stop();
                root.activeOpacity = 1.0;
                if (root.autoSelect && root.filteredItems.length === 1 && root.customFormat !== "f") {
                    root.selectedIndex = 0;
                    var seq = root._loadSeq;
                    Qt.callLater(function() {
                        if (root._sessionOpen && root._ownsShell && root._loadSeq === seq) {
                            root.launchSelected();
                        }
                    });
                }
            }
        }
    }

    Process {
        id: searchProc
        property int activeSeq: 0
        running: false
        stdout: SplitParser {
            splitMarker: root.itemSep
            onRead: line => {
                if (!root._sessionOpen || root._destroyed || root.isFadingOut || searchProc.activeSeq !== root._loadSeq) return;
                root.pushItem(line);
            }
        }
        onRunningChanged: {
            if (!running) {
                if (!root._sessionOpen || root._destroyed || root.isFadingOut || searchProc.activeSeq !== root._loadSeq) return;
                root.flushLoadedItems();
                root.listLoadComplete = true;
                root.resultsHeight = root.calculateResultsHeight();
                root._holdingBodyHeight = false;
                holdBodyHeightTimer.stop();
                root.activeOpacity = 1.0;
            }
        }
    }

    Timer {
        id: filterDebounce
        repeat: false
        onTriggered: root.filterItems(shell.searchInput.text)
    }

    function calculateItemScore(item, tokens) {
        var score = 0;
        var display = (item && item.cleanDisplay !== undefined) ? item.cleanDisplay : cleanText(item.display || "");

        for (var t = 0; t < tokens.length; t++) {
            var token = tokens[t];
            if (token === "") continue;

            var exactIdx = display.indexOf(token);
            if (exactIdx === 0) {
                score += 1000 - display.length;
            } else if (exactIdx > 0 && matchMode !== "prefix") {
                score += 500 - exactIdx - display.length;
            } else if (matchMode === "fuzzy") {
                var tokenScore = 0;
                var needleIdx = 0;
                var lastMatchIdx = -1;
                var firstMatchIdx = -1;
                var consecutiveCount = 0;

                for (var j = 0; j < display.length && needleIdx < token.length; j++) {
                    if (display.charAt(j) === token.charAt(needleIdx)) {
                        if (firstMatchIdx === -1) {
                            firstMatchIdx = j;
                        }
                        var charScore = 10;
                        if (lastMatchIdx !== -1 && j === lastMatchIdx + 1) {
                            consecutiveCount++;
                            charScore += 20 * consecutiveCount;
                        } else {
                            consecutiveCount = 0;
                        }
                        if (j === 0 || display.charAt(j - 1) === ' ' || display.charAt(j - 1) === '/' || display.charAt(j - 1) === '-' || display.charAt(j - 1) === '_') {
                            charScore += 30;
                        }
                        tokenScore += charScore;
                        lastMatchIdx = j;
                        needleIdx++;
                    }
                }

                if (needleIdx === token.length) {
                    var distance = lastMatchIdx - firstMatchIdx + 1;
                    tokenScore -= distance;
                    tokenScore -= firstMatchIdx;
                    score += tokenScore;
                } else {
                    return -1;
                }
            } else {
                return -1;
            }
        }
        return score;
    }

    function filterItems(query) {
        if (resultsList) {
            resultsList.mouseNavActive = false;
        }
        if (execSearchCmd !== "") {
            root._loadSeq++;
            listProc.running = false;
            searchProc.activeSeq = root._loadSeq;
            var cdPartS = customCwd !== "" ? ("if [ -n \"$2\" ]; then cd \"$2\" 2>/dev/null || true; fi; ") : "";
            searchProc.command = ["/bin/sh", "-c", cdPartS + "eval \"$0\"", execSearchCmd, query, customCwd];
            searchProc.running = true;
            selectedIndex = customFormat === "f" ? -1 : 0;
            return;
        }

        var q = cleanText(query);
        if (q.trim() === "") {
            filteredItems = allItems.slice();
            selectedIndex = customFormat === "f" ? -1 : 0;
            filteredItemsChanged();
        } else {
            var tokens = tokenize ? q.split(/\s+/).filter(t => t.length > 0) : [q];
            var scoredResults = [];
            for (var i = 0; i < allItems.length; i++) {
                var score = calculateItemScore(allItems[i], tokens);
                if (score >= 0) {
                    scoredResults.push({ item: allItems[i], score: score });
                }
            }
            scoredResults.sort(function(a, b) {
                return b.score - a.score;
            });
            var res = [];
            for (var j = 0; j < scoredResults.length; j++) {
                res.push(scoredResults[j].item);
            }
            filteredItems = res;
            selectedIndex = customFormat === "f" ? -1 : 0;
            filteredItemsChanged();
        }

        if (autoSelect && listLoadComplete && filteredItems.length === 1 && customFormat !== "f") {
            selectedIndex = 0;
            Qt.callLater(launchSelected);
        }
    }

    function applyFormat(text) {
        if (customFormat === "q") return '"' + text.replace(/"/g, '\\"') + '"';
        if (customFormat === "e") return "'" + text.replace(/'/g, "'\\''") + "'";
        return text;
    }

    function _cdPrefix() {
        return customCwd !== "" ? ("cd " + _singleQuote(customCwd) + " 2>/dev/null || true; ") : "";
    }

    function buildPosCommand(item, cmdStr) {
        var cmd = ["/bin/sh", "-c", _cdPrefix() + "eval \"$0\"", cmdStr];
        for (var j = 1; j < argPosition; j++) cmd.push("");
        cmd.push(item);
        return cmd;
    }

    function buildStdinCommand(item, cmdStr) {
        return ["/bin/sh", "-c", _cdPrefix() + "printf '%s\\n' \"$0\" | sh -c \"$1\"", item, cmdStr];
    }

    function launchSelected(execCmdOverride) {
        if (!root._sessionOpen || !root._ownsShell) return;
        var resolved = (execCmdOverride !== undefined && execCmdOverride !== "")
                       ? execCmdOverride
                       : null;

        if (customFormat === "f") {
            var typed = shell.searchInput.text;
            var targetCmd = resolved !== null ? resolved : customExecCmd;
            if (targetCmd !== "") {
                Quickshell.execDetached(buildPosCommand(typed, targetCmd));
            }
            if (closeOnExec) closeLauncher();
            return;
        }

        if (multiSelect && selectedValues.length > 0) {
            var joined = selectedValues.join(outputSep);
            var formatted = applyFormat(joined);
            var realCmd = resolved !== null ? resolved : customExecCmd;
            if (realCmd !== "") {
                Quickshell.execDetached(["/bin/sh", "-c",
                    _cdPrefix() + "printf '%s' \"$0\" | sh -c \"$1\"", formatted, realCmd]);
            }
            if (closeOnExec) closeLauncher();
            return;
        }

        if (filteredItems.length === 0) {
            if (!noMatchExec) return;
            var typedTxt = shell.searchInput.text;
            if (typedTxt === "") return;
            var formattedTxt = applyFormat(typedTxt);
            var realCmd2 = resolved !== null ? resolved : customExecCmd;
            if (realCmd2 !== "") {
                Quickshell.execDetached(buildStdinCommand(formattedTxt, realCmd2));
            }
            if (closeOnExec) closeLauncher();
            return;
        }

        var idx = Math.max(0, Math.min(selectedIndex < 0 ? 0 : selectedIndex, filteredItems.length - 1));
        var toSend = "";
        if (customFormat === "i")      toSend = String(idx);
        else if (customFormat === "d") toSend = String(idx + 1);
        else                           toSend = filteredItems[idx].value;
        toSend = applyFormat(toSend);

        var realCmd3 = resolved !== null ? resolved : customExecCmd;
        if (realCmd3 !== "") {
            Quickshell.execDetached(buildStdinCommand(toSend, realCmd3));
        }
        if (closeOnExec) closeLauncher();
    }

    function closeLauncher() {
        if (!shell || shell.isClosing || !shell.active || !root._ownsShell) return;
        shell.closeShell();
    }

    function forceHideImmediate() {
        if (shell && root._ownsShell) shell.forceHideImmediate();
    }

    function _doClose() {
        root._sessionOpen = false;
        root._loadSeq++;
        root._holdingBodyHeight = false;
        holdBodyHeightTimer.stop();
        root._fadingOut = false;
        bodyFadeAnim.enabled = false;
        root._bodyOpacity = 1.0;
        bodyFadeAnim.enabled = Qt.binding(() => Theme.animationsEnabled && !GamemodeService.gamemodeActive);
        fadeOutTimer.stop();
        fadeOutTimer.pendingData = null;
        isFadingOut = false;
        filterDebounce.stop();
        if (listProc.running) listProc.running = false;
        if (searchProc.running) searchProc.running = false;
        prevItems = [];
        prevPlaceholder = "";
        prevIcon = "";
        prevMesgText = "";
        prevAnim.enabled = false;
        prevOpacity = 0.0;
        prevAnim.enabled = Qt.binding(() => Theme.animationsEnabled && !GamemodeService.gamemodeActive);
        activeAnim.enabled = false;
        activeOpacity = 1.0;
        activeAnim.enabled = Qt.binding(() => Theme.animationsEnabled && !GamemodeService.gamemodeActive);
        allItems = [];
        filteredItems = [];
        _rawLines = [];
        selectedValues = [];
        selectedIndex = 0;
        resultsHeight = 0;
        listLoadComplete = false;
        if (shell && root._ownsShell) {
            shell.resetSearchInput();
        }
        _flushWaitSockets("DONE");
        root.closedDone();
    }

    function calculateResultsHeight() {
        var items = filteredItems;
        if (items.length === 0) return 0;
        var n = Math.min(items.length, customLines);
        var h = 0;
        for (var i = 0; i < n; i++) {
            h += items[i].isImage ? 132 : 44;
        }
        return h + 16;
    }

    onFilteredItemsChanged: {
        if (listLoadComplete && !isFadingOut) {
            resultsHeight = calculateResultsHeight();
        }
    }

    onListLoadCompleteChanged: {
        if (listLoadComplete && !isFadingOut) {
            resultsHeight = calculateResultsHeight();
        }
    }

    function _resetAllConfigDefaults() {
        customCwd = "";
        placeholder = "Selecciona una opción...";
        customIcon = "";
        customListCmd = "";
        customExecCmd = "";
        execSearchCmd = "";
        initialQuery = "";
        mesgText = "";
        displaySep = "|||";
        outputSep = "\n";
        customFormat = "s";
        argPosition = 1;
        selectedIndex = 0;
        passwordMode = false;
        noMatchExec = false;
        autoSelect = false;
        tokenize = false;
        multiSelect = false;
        iconsInRows = false;
        imagesInRows = false;
        iconsColorize = false;
        customMarkup = false;
        ignoreAccents = true;
        closeOnExec = true;
        customLines = 8;
        itemSep = "\n";
        debounceMs = 0;
        matchMode = "substring";
        customWidth = 560;
        customAnchor = "center";
        marginTop = 80;
        marginBottom = 80;
        keyCustom = ({});

        _overrideBgOpacity = -1;
        _overrideCompactRadius = -2;
        _overrideExpandedRadius = -2;
        _overrideHighlightRadius = -2;
        _overrideShowSeparator = -1;
        _overrideShowHighlightIndicator = -1;
        _overrideAdaptiveHighlightContrast = -1;
        _overrideHighContrastHighlight = -1;
    }

    function applyConfigData(rawData) {
        var data = (rawData && typeof rawData === "object") ? rawData : {};
        listLoadComplete = false;
        _resetAllConfigDefaults();

        if (data.CUSTOM_CWD !== undefined && data.CUSTOM_CWD !== null) {
            customCwd = String(data.CUSTOM_CWD);
        }
        if (data.CUSTOM_PLACEHOLDER !== undefined) placeholder = String(data.CUSTOM_PLACEHOLDER);
        if (data.CUSTOM_ICON !== undefined) customIcon = String(data.CUSTOM_ICON);
        if (data.CUSTOM_LIST_CMD !== undefined) customListCmd = String(data.CUSTOM_LIST_CMD);
        if (data.CUSTOM_EXEC_CMD !== undefined) customExecCmd = String(data.CUSTOM_EXEC_CMD);
        if (data.CUSTOM_EXEC_SEARCH_CMD !== undefined) execSearchCmd = String(data.CUSTOM_EXEC_SEARCH_CMD);
        if (data.CUSTOM_INITIAL_QUERY !== undefined) initialQuery = String(data.CUSTOM_INITIAL_QUERY);
        if (data.CUSTOM_MESG !== undefined) mesgText = String(data.CUSTOM_MESG);
        if (data.displaySep !== undefined && data.displaySep !== "") {
            displaySep = String(data.displaySep);
        } else if (data.CUSTOM_DISPLAY_SEP !== undefined && data.CUSTOM_DISPLAY_SEP !== "") {
            displaySep = String(data.CUSTOM_DISPLAY_SEP);
        }
        if (data.CUSTOM_OUTPUT_SEP !== undefined && data.CUSTOM_OUTPUT_SEP !== "") {
            outputSep = String(data.CUSTOM_OUTPUT_SEP);
        }

        var rawFormat = (data.CUSTOM_FORMAT !== undefined ? String(data.CUSTOM_FORMAT) : "s").trim();
        if (rawFormat.charAt(0) === "f") {
            customFormat = "f";
            selectedIndex = -1;
            var numStr = rawFormat.substring(1);
            var num = numStr === "" ? 1 : parseInt(numStr, 10);
            argPosition = (isNaN(num) || num < 1) ? 1 : num;
        } else {
            customFormat = rawFormat !== "" ? rawFormat : "s";
            argPosition = 1;
        }

        passwordMode = envBool(data.CUSTOM_PASSWORD);
        noMatchExec = envBool(data.CUSTOM_NO_MATCH_EXEC);
        autoSelect = envBool(data.CUSTOM_AUTO_SELECT);
        tokenize = envBool(data.CUSTOM_TOKENIZE);
        multiSelect = envBool(data.CUSTOM_MULTI_SELECT);
        iconsInRows = envBool(data.CUSTOM_ICONS_IN_ROWS);
        imagesInRows = envBool(data.CUSTOM_IMAGES_IN_ROWS);
        iconsColorize = envBool(data.CUSTOM_ICONS_COLORIZE);
        customMarkup = envBool(data.CUSTOM_MARKUP);
        ignoreAccents = (data.CUSTOM_IGNORE_ACCENTS !== undefined && String(data.CUSTOM_IGNORE_ACCENTS) !== "")
            ? envBool(data.CUSTOM_IGNORE_ACCENTS)
            : true;
        closeOnExec = (data.CUSTOM_CLOSE_ON_EXEC !== undefined && String(data.CUSTOM_CLOSE_ON_EXEC) !== "")
            ? envBool(data.CUSTOM_CLOSE_ON_EXEC)
            : true;

        if (data.CUSTOM_LINES !== undefined) {
            var n = parseInt(String(data.CUSTOM_LINES).trim(), 10);
            if (!isNaN(n) && n >= 1) customLines = n;
        }
        if (data.CUSTOM_SEP !== undefined && data.CUSTOM_SEP !== "") {
            var sep = String(data.CUSTOM_SEP);
            itemSep = (sep === "\\0" || sep.toUpperCase() === "NUL") ? "\0" : sep;
        }
        if (data.CUSTOM_DEBOUNCE_MS !== undefined) {
            var n2 = parseInt(String(data.CUSTOM_DEBOUNCE_MS).trim(), 10);
            if (!isNaN(n2) && n2 >= 0) debounceMs = n2;
        }
        if (data.CUSTOM_MATCH !== undefined) {
            var v = String(data.CUSTOM_MATCH).trim().toLowerCase();
            if (v === "substring" || v === "prefix" || v === "fuzzy") matchMode = v;
        }
        if (data.CUSTOM_WIDTH !== undefined) {
            var n3 = parseInt(String(data.CUSTOM_WIDTH).trim(), 10);
            if (!isNaN(n3) && n3 >= 100) customWidth = n3;
        }
        if (data.CUSTOM_ANCHOR !== undefined) {
            var v2 = String(data.CUSTOM_ANCHOR).trim().toLowerCase();
            if (v2 === "top" || v2 === "center" || v2 === "bottom") customAnchor = v2;
        }
        if (data.CUSTOM_MARGIN_TOP !== undefined) {
            var n4 = parseInt(String(data.CUSTOM_MARGIN_TOP).trim(), 10);
            if (!isNaN(n4) && n4 >= 0) marginTop = n4;
        }
        if (data.CUSTOM_MARGIN_BOTTOM !== undefined) {
            var n5 = parseInt(String(data.CUSTOM_MARGIN_BOTTOM).trim(), 10);
            if (!isNaN(n5) && n5 >= 0) marginBottom = n5;
        }

        // Overrides de apariencia opcionales por invocación
        if (data.CUSTOM_BG_OPACITY !== undefined && data.CUSTOM_BG_OPACITY !== "") {
            var bo = parseFloat(String(data.CUSTOM_BG_OPACITY));
            if (!isNaN(bo) && bo >= 0 && bo <= 1) _overrideBgOpacity = bo;
        }
        if (data.CUSTOM_COMPACT_RADIUS !== undefined && data.CUSTOM_COMPACT_RADIUS !== "") {
            var cr = parseInt(String(data.CUSTOM_COMPACT_RADIUS), 10);
            if (!isNaN(cr)) _overrideCompactRadius = cr;
        }
        if (data.CUSTOM_EXPANDED_RADIUS !== undefined && data.CUSTOM_EXPANDED_RADIUS !== "") {
            var er = parseInt(String(data.CUSTOM_EXPANDED_RADIUS), 10);
            if (!isNaN(er)) _overrideExpandedRadius = er;
        }
        if (data.CUSTOM_HIGHLIGHT_RADIUS !== undefined && data.CUSTOM_HIGHLIGHT_RADIUS !== "") {
            var hr = parseInt(String(data.CUSTOM_HIGHLIGHT_RADIUS), 10);
            if (!isNaN(hr)) _overrideHighlightRadius = hr;
        }
        if (data.CUSTOM_SHOW_SEPARATOR !== undefined && data.CUSTOM_SHOW_SEPARATOR !== "") {
            _overrideShowSeparator = envBool(data.CUSTOM_SHOW_SEPARATOR) ? 1 : 0;
        }
        if (data.CUSTOM_SHOW_HIGHLIGHT_INDICATOR !== undefined && data.CUSTOM_SHOW_HIGHLIGHT_INDICATOR !== "") {
            _overrideShowHighlightIndicator = envBool(data.CUSTOM_SHOW_HIGHLIGHT_INDICATOR) ? 1 : 0;
        }
        if (data.CUSTOM_ADAPTIVE_HIGHLIGHT_CONTRAST !== undefined && data.CUSTOM_ADAPTIVE_HIGHLIGHT_CONTRAST !== "") {
            _overrideAdaptiveHighlightContrast = envBool(data.CUSTOM_ADAPTIVE_HIGHLIGHT_CONTRAST) ? 1 : 0;
        }
        if (data.CUSTOM_HIGH_CONTRAST_HIGHLIGHT !== undefined && data.CUSTOM_HIGH_CONTRAST_HIGHLIGHT !== "") {
            _overrideHighContrastHighlight = envBool(data.CUSTOM_HIGH_CONTRAST_HIGHLIGHT) ? 1 : 0;
        }

        var keys = {};
        for (var i = 1; i <= 9; i++) {
            var val = data["CUSTOM_KEY_CUSTOM_" + i];
            if (val && val !== "") {
                keys[i] = String(val);
            }
        }
        keyCustom = keys;

        if (initialQuery !== "") {
            shell.searchInput.text = initialQuery;
            shell.searchInput.cursorPosition = initialQuery.length;
        }

        root._loadSeq++;
        var seq = root._loadSeq;
        if (execSearchCmd !== "") {
            listProc.running = false;
            Qt.callLater(function() {
                if (root._sessionOpen && !root._destroyed && root._loadSeq === seq) {
                    root.filterItems(shell.searchInput.text);
                }
            });
        } else if (customListCmd !== "") {
            listProc.running = false;
            listProc.activeSeq = seq;
            var cdPart = customCwd !== "" ? ("if [ -n \"$1\" ]; then cd \"$1\" 2>/dev/null || true; fi; ") : "";
            listProc.command = ["/bin/sh", "-c",
                cdPart +
                "_f=$(mktemp \"" + _xdgDir + "/qs-list-XXXXXX.sh\"); " +
                "printf '%s' \"$0\" > \"$_f\"; sh \"$_f\"; rm -f \"$_f\"",
                customListCmd, customCwd];
            Qt.callLater(function() {
                if (root._sessionOpen && !root._destroyed && root._loadSeq === seq) {
                    listProc.running = true;
                }
            });
        } else {
            listProc.running = false;
            allItems = [];
            filteredItems = [];
            _rawLines = [];
            resultsHeight = 0;
            root._holdingBodyHeight = false;
            holdBodyHeightTimer.stop();
            listLoadComplete = true;
            activeOpacity = 1.0;
        }

        shell.focusInput();
    }

    function openFromData(data) {
        if (!shell) return;
        if (root.active && !shell.isClosing && root._ownsShell) {
            refreshFromData(data);
            return;
        }

        var isHandover = shell.active && !shell.isClosing && !root._ownsShell;
        var payloadObj = (data && typeof data === "object") ? data : {};
        var hasAsyncList = (payloadObj.CUSTOM_EXEC_SEARCH_CMD !== undefined && String(payloadObj.CUSTOM_EXEC_SEARCH_CMD) !== "")
            || (payloadObj.CUSTOM_LIST_CMD !== undefined && String(payloadObj.CUSTOM_LIST_CMD) !== "");

        root.aboutToOpen();
        shell.requestOpen(root.ownerId, function(prevBodyH, prevExp) {
            root._sessionOpen = true;
            root._loadSeq++;
            root._fadingOut = false;
            fadeOutTimer.stop();
            fadeOutTimer.pendingData = null;
            isFadingOut = false;
            filterDebounce.stop();
            if (listProc.running) listProc.running = false;
            if (searchProc.running) searchProc.running = false;

            prevItems = [];
            prevPlaceholder = "";
            prevIcon = "";
            prevMesgText = "";
            prevAnim.enabled = false;
            prevOpacity = 0.0;
            prevAnim.enabled = Qt.binding(() => Theme.animationsEnabled && !GamemodeService.gamemodeActive);
            activeAnim.enabled = false;
            activeOpacity = 1.0;
            activeAnim.enabled = Qt.binding(() => Theme.animationsEnabled && !GamemodeService.gamemodeActive);

            allItems = [];
            filteredItems = [];
            _rawLines = [];
            selectedValues = [];
            selectedIndex = 0;
            resultsHeight = 0;
            shell.resetSearchInput();

            if (isHandover && prevBodyH > 0 && hasAsyncList) {
                root._heldBodyHeight = prevBodyH;
                root._heldExpanded = prevExp;
                root._holdingBodyHeight = true;
                holdBodyHeightTimer.restart();
            } else {
                root._holdingBodyHeight = false;
                holdBodyHeightTimer.stop();
            }

            if (isHandover) {
                bodyFadeAnim.enabled = false;
                root._bodyOpacity = 0.0;
                bodyFadeAnim.enabled = Qt.binding(() => Theme.animationsEnabled && !GamemodeService.gamemodeActive);
                root._bodyOpacity = 1.0;
            } else {
                bodyFadeAnim.enabled = false;
                root._bodyOpacity = 1.0;
                bodyFadeAnim.enabled = Qt.binding(() => Theme.animationsEnabled && !GamemodeService.gamemodeActive);
            }

            applyConfigData(payloadObj);
        });
    }

    function refreshFromData(data) {
        if (!shell) return;
        var focused = shell.resolveFocusedScreen();
        if (shell.isDifferentMonitor(focused)) {
            shell.migrateToMonitor(focused);
        }

        shell.restartScrollbarCooldown();

        if (!isFadingOut) {
            prevItems = filteredItems;
            prevPlaceholder = placeholder;
            prevIcon = customIcon;
            prevMesgText = mesgText;

            prevAnim.enabled = false;
            prevOpacity = 1.0;
            prevAnim.enabled = Qt.binding(() => Theme.animationsEnabled && !GamemodeService.gamemodeActive);

            activeAnim.enabled = false;
            activeOpacity = 0.0;
            activeAnim.enabled = Qt.binding(() => Theme.animationsEnabled && !GamemodeService.gamemodeActive);

            prevOpacity = 0.0;

            if (root._ownsShell) {
                shell.prevIconSource = customIcon !== "" ? Theme.iconsPath + customIcon : "";
                shell.prevPlaceholderText = placeholder;
                shell.setSearchOpacityImmediate(0.0, 1.0);
                shell.prevOpacity = 0.0;
            }
        }

        root._loadSeq++;
        isFadingOut = true;
        if (listProc.running) listProc.running = false;
        if (searchProc.running) searchProc.running = false;
        filterDebounce.stop();

        fadeOutTimer.pendingData = data;
        fadeOutTimer.restart();
    }

    Timer {
        id: fadeOutTimer
        interval: 150
        repeat: false
        property var pendingData: null
        onTriggered: {
            root.prevItems = [];
            root.prevPlaceholder = "";
            root.prevIcon = "";
            root.prevMesgText = "";

            root.allItems = [];
            root.filteredItems = [];
            root._rawLines = [];
            root.selectedValues = [];
            root.selectedIndex = 0;
            if (root.shell && root._ownsShell) {
                root.shell.resetSearchInput();
                root.shell.prevIconSource = "";
                root.shell.prevPlaceholderText = "";
                root.shell.activeOpacity = 1.0;
            }

            var nextData = pendingData;
            pendingData = null;
            root.applyConfigData(nextData);
            root.isFadingOut = false;
        }
    }

    // ── Servidor socket UNIX para disparo instantáneo (<1 ms vía qs-helper) ──
    // Se arma tras 800ms para no colisionar con el SocketServer de la instancia
    // anterior durante Quickshell.reload() (que borra el .sock en su destructor).
    Timer {
        id: socketArmTimer
        interval: 800
        repeat: false
        running: !root.standaloneMode && !root._destroyed
        onTriggered: root._socketArmed = true
    }

    SocketServer {
        id: server
        active: !root.standaloneMode && !root._destroyed && root._socketArmed
        path: root.socketPath

        handler: Socket {
            id: clientSock

            onConnectedChanged: {
                if (!connected) {
                    var idx = root._waitSockets.indexOf(clientSock);
                    if (idx !== -1) {
                        var copy = root._waitSockets.slice();
                        copy.splice(idx, 1);
                        root._waitSockets = copy;
                    }
                }
            }

            parser: SplitParser {
                onRead: msg => {
                    if (root._destroyed || !msg || msg.trim() === "") return;
                    var parsed = null;
                    try {
                        parsed = JSON.parse(msg);
                    } catch (e) {
                        root._replyAndClose(clientSock, "ERR");
                        return;
                    }
                    if (!parsed || typeof parsed !== "object") {
                        root._replyAndClose(clientSock, "ERR");
                        return;
                    }

                    var act = parsed._action || "open";
                    if (act === "status") {
                        root._replyAndClose(clientSock, (root.active && !shell.isClosing) ? "ACTIVE" : "INACTIVE");
                        return;
                    }
                    if (act === "close") {
                        root.closeLauncher();
                        root._replyAndClose(clientSock, "OK");
                        return;
                    }

                    var payload = (parsed.data && typeof parsed.data === "object") ? parsed.data : parsed;
                    if (parsed._wait === true) {
                        var copy = root._waitSockets.slice();
                        copy.push(clientSock);
                        root._waitSockets = copy;
                    } else {
                        root._replyAndClose(clientSock, "OK");
                    }
                    root.openFromData(payload);
                }
            }
        }
    }

    // ── IPC estándar Quickshell ───────────────────────────────────────────────
    IpcHandler {
        target: "customLauncher"
        enabled: !root.standaloneMode

        function open(jsonData: string) {
            var data = {};
            if (jsonData && jsonData.trim() !== "") {
                try {
                    data = JSON.parse(jsonData);
                } catch (e) {
                    console.warn("[CustomLauncher] Invalid JSON in open():", e);
                }
            }
            root.openFromData(data);
        }

        function refresh(jsonData: string) {
            var data = {};
            if (jsonData && jsonData.trim() !== "") {
                try {
                    data = JSON.parse(jsonData);
                } catch (e) {
                    console.warn("[CustomLauncher] Invalid JSON in refresh():", e);
                }
            }
            root.openFromData(data);
        }

        function close() {
            root.closeLauncher();
        }

        function closeImmediate() {
            root.forceHideImmediate();
        }

        function isActive(): bool {
            return root.active && !shell.isClosing;
        }
    }

    // ── Bindings y conexión hacia el cascarón compartido ─────────────────────
    readonly property int _mesgH: root.mesgText !== "" ? 22 : 0

    Binding { target: root.shell; property: "pillWidth"; value: root.customWidth; when: root._ownsShell }
    Binding { target: root.shell; property: "pillHeight"; value: 52; when: root._ownsShell }
    Binding { target: root.shell; property: "pillAnchor"; value: root.customAnchor; when: root._ownsShell }
    Binding { target: root.shell; property: "marginTop"; value: root.marginTop; when: root._ownsShell }
    Binding { target: root.shell; property: "marginBottom"; value: root.marginBottom; when: root._ownsShell }
    Binding { target: root.shell; property: "bodyHeight"; value: root._holdingBodyHeight ? root._heldBodyHeight : (root._mesgH + root.resultsHeight); when: root._ownsShell }
    Binding { target: root.shell; property: "expanded"; value: root._holdingBodyHeight ? root._heldExpanded : (root.resultsHeight > 0); when: root._ownsShell }
    Binding { target: root.shell; property: "bgOpacity"; value: root.effectiveBgOpacity; when: root._ownsShell }
    Binding { target: root.shell; property: "compactRadius"; value: root.effectiveCompactRadius; when: root._ownsShell }
    Binding { target: root.shell; property: "expandedRadius"; value: root.effectiveExpandedRadius; when: root._ownsShell }
    Binding { target: root.shell; property: "adaptiveHighlightContrast"; value: root.adaptiveHighlightContrast; when: root._ownsShell }
    Binding { target: root.shell; property: "highContrastHighlight"; value: root.highContrastHighlight; when: root._ownsShell }
    Binding { target: root.shell; property: "backdropTriggerKey"; value: (root.shell ? root.shell.searchInput.text : "") + "|" + Math.round(root.shell ? root.shell.cardHeight : 0); when: root._ownsShell }
    Binding { target: root.shell; property: "iconSource"; value: root.customIcon !== "" ? Theme.iconsPath + root.customIcon : ""; when: root._ownsShell }
    Binding { target: root.shell; property: "iconColor"; value: Theme.text; when: root._ownsShell }
    Binding { target: root.shell; property: "iconOpacity"; value: 0.5; when: root._ownsShell }
    Binding { target: root.shell; property: "iconMipmap"; value: true; when: root._ownsShell }
    Binding { target: root.shell; property: "placeholderText"; value: root.placeholder; when: root._ownsShell }
    Binding { target: root.shell; property: "showPlaceholder"; value: root.shell ? root.shell.searchInput.text.length === 0 : true; when: root._ownsShell }
    Binding { target: root.shell; property: "passwordMode"; value: root.passwordMode; when: root._ownsShell }
    Binding {
        target: root.shell
        property: "sendActive"
        value: root.customFormat === "f"
            || root.filteredItems.length > 0
            || (root.noMatchExec && root.shell && root.shell.searchInput.text !== "")
            || (root.multiSelect && root.selectedValues.length > 0)
        when: root._ownsShell
    }
    Binding { target: root.shell; property: "resultsListItem"; value: resultsList; when: root._ownsShell }

    Connections {
        target: root.shell
        function onClosed() {
            if (root._sessionOpen || root._ownsShell || root._fadingOut || root.allItems.length > 0 || root.prevItems.length > 0) {
                root._doClose();
            }
        }
        function onHandoverFadeOut(outgoingOwnerId) {
            if (outgoingOwnerId === root.ownerId) {
                root._fadingOut = true;
                bodyFadeAnim.enabled = true;
                root._bodyOpacity = 0.0;
            }
        }
        function onHandoverAborted(ownerId) {
            if (ownerId === root.ownerId) {
                root._fadingOut = false;
                bodyFadeAnim.enabled = true;
                root._bodyOpacity = 1.0;
            }
        }
        function onHandoverCleanup(outgoingOwnerId) {
            if (outgoingOwnerId === root.ownerId) {
                root._doClose();
            }
        }
    }

    Connections {
        target: root.shell
        enabled: root._ownsShell

        function onEscapePressed() { root.closeLauncher(); }
        function onSendClicked() { root.launchSelected(); }

        function onSearchTextChanged(text) {
            if (root.debounceMs <= 0) root.filterItems(text);
            else { filterDebounce.interval = root.debounceMs; filterDebounce.restart(); }
        }

        function onReturnPressed() { root.launchSelected(); }

        function onUpPressed() {
            resultsList.registerNavKey();
            if (root.filteredItems.length > 0) {
                root.selectedIndex = root.selectedIndex <= 0 ? root.filteredItems.length - 1 : root.selectedIndex - 1;
            }
        }

        function onDownPressed() {
            resultsList.registerNavKey();
            if (root.filteredItems.length > 0) {
                root.selectedIndex = root.selectedIndex >= root.filteredItems.length - 1 ? 0 : root.selectedIndex + 1;
            }
        }

        function onTabPressed(event) {
            if (root.multiSelect && root.filteredItems.length > 0) {
                var idx = Math.max(0, root.selectedIndex);
                var val = root.filteredItems[idx].value;
                var copy = root.selectedValues.slice();
                var pos = copy.indexOf(val);
                if (pos === -1) copy.push(val);
                else copy.splice(pos, 1);
                root.selectedValues = copy;
                root.selectedValuesChanged();
                event.accepted = true;
            }
        }

        function onKeyPressed(event) {
            if ((event.modifiers & Qt.ControlModifier)
                && event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
                var n = event.key - Qt.Key_0;
                if (root.keyCustom[n]) {
                    root.launchSelected(root.keyCustom[n]);
                    event.accepted = true;
                }
                return;
            }
            if ((event.modifiers & Qt.ControlModifier) && (event.key === Qt.Key_N || event.key === Qt.Key_J)) {
                resultsList.registerNavKey();
                if (root.filteredItems.length > 0) {
                    root.selectedIndex = root.selectedIndex >= root.filteredItems.length - 1 ? 0 : root.selectedIndex + 1;
                }
                event.accepted = true;
                return;
            }
            if ((event.modifiers & Qt.ControlModifier) && (event.key === Qt.Key_P || event.key === Qt.Key_K)) {
                resultsList.registerNavKey();
                if (root.filteredItems.length > 0) {
                    root.selectedIndex = root.selectedIndex <= 0 ? root.filteredItems.length - 1 : root.selectedIndex - 1;
                }
                event.accepted = true;
                return;
            }
            if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_W) {
                var txt = shell.searchInput.text;
                var cursor = shell.searchInput.cursorPosition;
                if (cursor > 0) {
                    var i = cursor - 1;
                    while (i >= 0 && txt.charAt(i) === ' ') i--;
                    while (i >= 0 && txt.charAt(i) !== ' ') i--;
                    var startOfWord = i + 1;
                    shell.searchInput.text = txt.substring(0, startOfWord) + txt.substring(cursor);
                    shell.searchInput.cursorPosition = startOfWord;
                }
                event.accepted = true;
                return;
            }
            if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_U) {
                var txt2 = shell.searchInput.text;
                var cursor2 = shell.searchInput.cursorPosition;
                shell.searchInput.text = txt2.substring(cursor2);
                shell.searchInput.cursorPosition = 0;
                event.accepted = true;
                return;
            }
            if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_A) {
                shell.searchInput.cursorPosition = 0;
                event.accepted = true;
                return;
            }
            if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_E) {
                shell.searchInput.cursorPosition = shell.searchInput.text.length;
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_PageUp) {
                resultsList.registerNavKey();
                if (root.filteredItems.length > 0) {
                    root.selectedIndex = Math.max(0, root.selectedIndex - root.customLines);
                }
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_PageDown) {
                resultsList.registerNavKey();
                if (root.filteredItems.length > 0) {
                    root.selectedIndex = Math.min(root.filteredItems.length - 1, root.selectedIndex + root.customLines);
                }
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Home && !(event.modifiers & Qt.ControlModifier)) {
                resultsList.registerNavKey();
                if (root.filteredItems.length > 0) {
                    root.selectedIndex = 0;
                    event.accepted = true;
                }
                return;
            }
            if (event.key === Qt.Key_End && !(event.modifiers & Qt.ControlModifier)) {
                resultsList.registerNavKey();
                if (root.filteredItems.length > 0) {
                    root.selectedIndex = root.filteredItems.length - 1;
                    event.accepted = true;
                }
                return;
            }
        }
    }

    Item {
        id: customBody
        parent: root.shell ? root.shell.bodyParent : null
        anchors.fill: parent
        visible: (root._ownsShell || root._fadingOut) && opacity > 0.001
        opacity: root._bodyOpacity

        // ── Mensaje secundario (CUSTOM_MESG) ─────────────────────────────────
        Text {
            id: mesgLabel
            visible: root.mesgText !== ""
            anchors {
                top: parent.top
                left: parent.left; leftMargin: 20
                right: parent.right; rightMargin: 20
            }
            height: root._mesgH
            verticalAlignment: Text.AlignVCenter
            text: root.mesgText
            color: Theme.muted
            font { pixelSize: 12; family: Theme.fontFamily }
            elide: Text.ElideRight
            textFormat: root.customMarkup ? Text.RichText : Text.PlainText
            opacity: root.activeOpacity
        }

        Text {
            id: prevMesgLabel
            visible: root.prevMesgText !== ""
            anchors {
                top: parent.top
                left: parent.left; leftMargin: 20
                right: parent.right; rightMargin: 20
            }
            height: root._mesgH
            verticalAlignment: Text.AlignVCenter
            text: root.prevMesgText
            color: Theme.muted
            font { pixelSize: 12; family: Theme.fontFamily }
            elide: Text.ElideRight
            textFormat: root.customMarkup ? Text.RichText : Text.PlainText
            opacity: root.prevOpacity
        }

        // ── Separador ────────────────────────────────────────────────────────
        Rectangle {
            id: separator
            visible: root.filteredItems.length > 0 && root.showSeparator
            opacity: (root.filteredItems.length > 0 && root.showSeparator) ? 1 : 0
            anchors {
                top: mesgLabel.visible ? mesgLabel.bottom : parent.top
                left: parent.left; leftMargin: 16
                right: parent.right; rightMargin: 16
            }
            height: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
        }

        // ── Lista de resultados previa (cross-fade) ──────────────────────────
        ClippingRectangle {
            id: prevResultsClipping
            visible: root.prevItems.length > 0
            radius: 0
            color: "transparent"
            opacity: root.prevOpacity
            enabled: false

            anchors {
                top: mesgLabel.visible ? mesgLabel.bottom : parent.top
                topMargin: 4
                left: parent.left; leftMargin: 8
                right: parent.right; rightMargin: 8
                bottom: parent.bottom; bottomMargin: 4
            }

            ListView {
                id: prevResultsList
                anchors.fill: parent
                clip: true
                model: root.prevItems
                interactive: false

                ScrollBar.vertical: CustomScrollBar {
                    id: prevResultsSb
                    thickness: 3
                    gap: 3
                    thumbOpacity: 0.65
                    interactive: false
                    suppressed: !(shell && shell.scrollbarReady)
                }

                delegate: Rectangle {
                    required property var modelData
                    required property int index

                    readonly property bool isImage: modelData.isImage === true

                    width: prevResultsList.width - prevResultsSb.reservedSpace
                    height: isImage ? 132 : 44
                    radius: 10
                    color: "transparent"

                    Image {
                        id: rowIconPrev
                        visible: root.iconsInRows && !isImage && (modelData.icon || "") !== ""
                        anchors {
                            left: parent.left; leftMargin: 16
                            verticalCenter: parent.verticalCenter
                        }
                        width: visible ? 18 : 0
                        height: 18
                        source: visible ? (modelData.icon.indexOf("/") === 0 || modelData.icon.indexOf("file://") === 0 ? (modelData.icon.indexOf("file://") === 0 ? modelData.icon : "file://" + modelData.icon) : Theme.iconsPath + modelData.icon) : ""
                        sourceSize: Qt.size(18, 18)
                        fillMode: Image.PreserveAspectFit
                        layer.enabled: root._windowVisible && Boolean(modelData.iconColor)
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: modelData.iconColor ? modelData.iconColor : "transparent"
                        }
                    }

                    ClippingRectangle {
                        visible: isImage
                        anchors.centerIn: parent
                        width: 240
                        height: 112
                        radius: 8
                        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.5)

                        Image {
                            anchors.fill: parent
                            source: isImage ? "file://" + modelData.imgPath : ""
                            fillMode: Image.PreserveAspectCrop
                            sourceSize: Qt.size(240, 112)
                            asynchronous: true
                            cache: false
                        }
                    }

                    Text {
                        visible: !isImage
                        anchors {
                            left: parent.left
                            leftMargin: rowIconPrev.visible ? 44 : 16
                            right: parent.right; rightMargin: 16
                            verticalCenter: parent.verticalCenter
                        }
                        text: modelData.display || ""
                        color: Theme.text
                        font { pixelSize: 14; family: Theme.fontFamily }
                        elide: Text.ElideRight
                        textFormat: root.customMarkup ? Text.RichText : Text.PlainText
                    }
                }
            }
        }

        // ── Lista de resultados ──────────────────────────────────────────────
        ClippingRectangle {
            id: resultsClipping
            visible: root.filteredItems.length > 0
            radius: 0
            color: "transparent"
            opacity: root.activeOpacity

            anchors {
                top: mesgLabel.visible ? mesgLabel.bottom : parent.top
                topMargin: 8
                left: parent.left; leftMargin: 8
                right: parent.right; rightMargin: 8
                bottom: parent.bottom; bottomMargin: 8
            }

            LauncherHighlight {
                id: hlRect
                listView: resultsList
                containerHeight: resultsClipping.height
                scrollbarReservedSpace: resultsList.reservedSpace
                itemTop: curIdx >= 0 ? resultsList.getItemTop(curIdx) : 0
                itemHeight: curIdx >= 0 ? resultsList.getItemHeight(curIdx) : 44
                defaultRowHeight: 44
                baseRadius: root.effectiveHighlightRadius
                expandedRadius: root.effectiveExpandedRadius
                showIndicator: root.showHighlightIndicator
                cardAnimating: Boolean(shell && shell.cardHeightAnimating)
                highContrastMode: root.effectiveHighContrast
            }

            LauncherResultsList {
                id: resultsList
                anchors.fill: parent
                clip: true

                model: root.filteredItems
                currentIndex: root.selectedIndex
                defaultRowHeight: 44
                scrollbarSuppressed: !(shell && shell.scrollbarReady)

                itemTopProvider: function(idx) {
                    var top = 0;
                    for (var i = 0; i < idx && i < root.filteredItems.length; i++) {
                        top += root.filteredItems[i].isImage ? 132 : 44;
                    }
                    return top;
                }
                itemHeightProvider: function(idx) {
                    if (idx >= 0 && idx < root.filteredItems.length) {
                        return root.filteredItems[idx].isImage ? 132 : 44;
                    }
                    return 44;
                }

                onItemHovered: function(idx) { root.selectedIndex = idx; }
                onWheelSelectIndex: function(idx) { root.selectedIndex = idx; }

                delegate: Rectangle {
                    required property var modelData
                    required property int index

                    readonly property bool isSel: index === root.selectedIndex
                    readonly property bool isMarked: root.multiSelect && root.selectedValues.indexOf(modelData.value) !== -1
                    readonly property bool isImage: modelData.isImage === true
                    readonly property color highlightColor: modelData.iconColor ? modelData.iconColor : Theme.accent
                    readonly property bool shouldColorizeIcon: Boolean(modelData.iconColor) || isSel
                    readonly property bool isLastItem: index === resultsList.count - 1

                    width: resultsList.width - resultsList.reservedSpace
                    height: isImage ? 132 : 44
                    topLeftRadius: root.effectiveHighlightRadius
                    topRightRadius: root.effectiveHighlightRadius
                    bottomLeftRadius: (isLastItem && root.effectiveHighlightRadius < root.effectiveExpandedRadius)
                        ? root.effectiveExpandedRadius
                        : root.effectiveHighlightRadius
                    bottomRightRadius: (isLastItem && root.effectiveHighlightRadius < root.effectiveExpandedRadius)
                        ? root.effectiveExpandedRadius
                        : root.effectiveHighlightRadius

                    color: (!isSel && resultsList.mouseNavActive && rowHov.containsMouse)
                          ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07)
                          : "transparent"
                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 100 }
                    }

                    HoverHandler { id: rowHov }

                    Rectangle {
                        visible: isMarked
                        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        width: 8; height: 8; radius: 4
                        color: isSel ? root.selectionFgColor(Theme.accent) : Theme.accent
                    }

                    Image {
                        id: rowIcon
                        visible: root.iconsInRows && !isImage && (modelData.icon || "") !== ""
                        anchors {
                            left: parent.left; leftMargin: 16
                            verticalCenter: parent.verticalCenter
                        }
                        width: visible ? 18 : 0
                        height: 18
                        source: visible ? (modelData.icon.indexOf("/") === 0 || modelData.icon.indexOf("file://") === 0 ? (modelData.icon.indexOf("file://") === 0 ? modelData.icon : "file://" + modelData.icon) : Theme.iconsPath + modelData.icon) : ""
                        sourceSize: Qt.size(18, 18)
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                        layer.enabled: root._windowVisible && shouldColorizeIcon
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: (isSel && root.effectiveHighContrast)
                                ? (modelData.iconColor ? Theme.readableOn(highlightColor, Theme.accent, 3.0) : Theme.textOn(Theme.accent))
                                : highlightColor
                        }
                    }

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
                        color:  Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.5)

                        Behavior on width {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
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
                            source: isImage ? "file://" + modelData.imgPath : ""
                            fillMode: Image.PreserveAspectCrop
                            sourceSize: Qt.size(240, 112)
                            smooth: true
                            mipmap: true
                            asynchronous: true
                            cache: false
                            visible: status === Image.Ready
                        }

                        Image {
                            anchors.centerIn: parent
                            visible: isImage && thumbImg.status !== Image.Ready
                            width: 48; height: 48
                            source: Theme.iconsPath + "image.svg"
                            sourceSize: Qt.size(48, 48)
                            opacity: 0.5
                            layer.enabled: root._windowVisible && isImage && thumbImg.status !== Image.Ready
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: Theme.text
                            }
                        }
                    }

                    MenuMarqueeText {
                        visible: !isImage
                        anchors {
                            left: parent.left
                            leftMargin: rowIcon.visible ? 44 : 16
                            right: parent.right
                            rightMargin: isMarked ? 30 : 16
                            verticalCenter: parent.verticalCenter
                        }
                        height: implicitHeight
                        text: modelData.display || ""
                        color: isSel ? root.selectionFgColor(Theme.accent) : Theme.text
                        pixelSize: 14
                        textFormat: root.customMarkup ? Text.RichText : Text.PlainText
                        active: isSel && root._windowVisible
                        pauseDuration: 1500
                        msPerPx: 12
                        minDuration: 0
                        animateColor: true
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        hoverEnabled: true
                        onPositionChanged: (mouse) => resultsList.handleItemHover(index, mouse, this)
                        onClicked: {
                            root.selectedIndex = index;
                            root.launchSelected();
                        }
                    }
                }
            }

            Rectangle {
                id: topEdgeFade
                visible: resultsClipping.visible && resultsList.contentHeight > resultsList.height
                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                }
                height: 14
                z: 10
                opacity: Math.max(0, Math.min(1.0, resultsList.contentY / 14))
                gradient: Gradient {
                    GradientStop { position: 0.0; color: shell ? shell.cardColor : "transparent" }
                    GradientStop { position: 1.0; color: "transparent" }
                }
                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 120 }
                }
            }

            Rectangle {
                id: bottomEdgeFade
                readonly property real maxScroll: Math.max(0, resultsList.contentHeight - resultsList.height)
                visible: resultsClipping.visible && resultsList.contentHeight > resultsList.height
                anchors {
                    bottom: parent.bottom
                    left: parent.left
                    right: parent.right
                }
                height: 14
                z: 10
                opacity: Math.max(0, Math.min(1.0, (maxScroll - resultsList.contentY) / 14))
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 1.0; color: shell ? shell.cardColor : "transparent" }
                }
                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 120 }
                }
            }
        }
    }

    Component.onDestruction: {
        root._destroyed = true;
        if (listProc.running) listProc.running = false;
        if (searchProc.running) searchProc.running = false;
        _flushWaitSockets("DONE");
    }
}
