// CustomLauncher.qml ─── Lanzador genérico residente tipo rofi -dmenu para Quickshell
import CripertoShell 1.0
import "LauncherMatchUtils.js" as MatchUtils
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
    property real confBgOpacity: standaloneMode ? 0.75 : AppService.effectiveBgOpacity
    property int  confCompactRadius: standaloneMode ? -1 : AppService.effectiveCompactRadius
    property int  confExpandedRadius: standaloneMode ? -1 : AppService.effectiveExpandedRadius
    property int  confHighlightRadius: standaloneMode ? 10 : AppService.effectiveHighlightRadius
    property bool confShowSeparator: standaloneMode ? true : AppService.show_separator
    property bool confShowHighlightIndicator: standaloneMode ? true : AppService.show_highlight_indicator
    property bool confAdaptiveHighlightContrast: standaloneMode ? true : AppService.adaptive_highlight_contrast
    property bool confHighContrastHighlight: standaloneMode ? false : AppService.high_contrast_highlight
    property bool confEnableAltShortcuts: standaloneMode ? true : AppService.enable_alt_number_shortcuts
    property bool confShowAltBadges: standaloneMode ? true : AppService.show_alt_number_badges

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
    property string placeholder:     I18n.t("launcher.custom.placeholder", "Selecciona una opción...")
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
    property string prevLayoutMode:  "list"
    property int    prevGridColumns: 3
    property int    prevGridCellHeight: 148
    property bool   prevCustomMarkup: false
    property int    prevHighlightRadius: 10
    property real   prevListContentY: 0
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
    property bool   _customLinesExplicit: false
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
    property var    selectedEntries:  []
    property var    keyCustom:        ({})
    property var    keyCustomRefresh: ({})
    property bool   iconsInRows:      false
    property bool   imagesInRows:     false
    property bool   iconsColorize:    false
    property int    _iconsColorizeMode: -1

    // Fase 4
    property int    customWidth:      560
    property string customAnchor:     "center"
    property int    marginTop:        80
    property int    marginBottom:     80
    property bool   customMarkup:     false

    // Fase 5
    property bool   ignoreAccents:    true

    // Launcher v2 (dmenu/wait, preview, grid, JSON/Rofi, back/poll/validate/history)
    property int    _maxCustomItems:      25000
    property int    _maxLineLen:          8192
    property bool   _suppressReparse:     false
    property bool   _deleteTempStdinAfterRead: false
    property int    _validateSeq:         0

    property bool   printSelection:       false
    property bool   _resultSent:          false
    property int    _exitCode:            0
    property string lastOutput:           ""
    property string _pendingTempStdinFile: ""
    property string _activeSearchQuery:   ""

    property string previewCmd:           ""
    property string previewPos:           "right"
    property int    previewWidth:         320
    property int    previewHeight:        240
    property int    previewDebounceMs:    120
    property string previewMode:          "auto"
    property int    _previewSeq:          0
    property string _previewEffectiveMode: "text"
    property string _previewImageSource:  ""
    property string _previewTextContent:  ""
    property string _previewTitle:        ""
    property string _previewSubtitle:     ""
    property bool   _currentItemHasStaticPreview: false

    property string layoutMode:           "list"
    readonly property bool isGridLayout:  layoutMode === "grid"
    property int    gridColumns:          3
    property int    gridCellHeight:       148
    property bool   _suppressScrollReset: false

    property bool   jsonRows:             false
    property bool   rofiScriptMode:       false
    property string rofiData:             ""
    property var    _headerActiveIndices: ({})
    property var    _headerUrgentIndices: ({})
    property bool   _rofiKeepSelection:   false
    property int    _pendingSelectedRow:  -1

    property string backCmd:              ""
    property bool   backOnEmptyBackspace: false
    property real   _justClearedByEditAt: 0
    property bool   refreshOnKey:         false
    property int    pollMs:               0
    property string validateCmd:          ""
    property string _savedMesgText:       ""
    property bool   _showingValidationError: false
    property string historyFile:          ""
    property var    _historyItems:        []
    property int    _historyIndex:        -1
    property string _historyDraft:        ""
    property bool   _suppressHistoryReset: false
    property real   _lastHistorySelfWriteMs: 0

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
        var base = (val === -1) ? HyprlandConfig.rounding : Math.max(0, val);
        if (_overrideExpandedRadius >= 0 && _overrideHighlightRadius < -1) {
            return Math.min(base, effectiveExpandedRadius);
        }
        return base;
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

    function _flushWaitSocketsPayload(status, output, exitCode) {
        if (root._resultSent) return;
        root._resultSent = true;
        root._exitCode = (exitCode !== undefined && exitCode !== null) ? Number(exitCode) : 0;
        root.lastOutput = (output !== undefined && output !== null) ? String(output) : "";
        var payload = JSON.stringify({
            status: status || "selected",
            output: root.lastOutput,
            code: root._exitCode
        });
        _flushWaitSockets(payload);
    }

    function _encodeLocalFileUrl(pathStr) {
        if (!pathStr) return "";
        return "file://" + encodeURI(String(pathStr)).replace(/#/g, "%23").replace(/\?/g, "%3F");
    }

    function _safeColor(raw) {
        if (raw === undefined || raw === null) return "";
        var s = String(raw).trim();
        if (s === "" || s.length > 80) return "";
        var css = MatchUtils.parseCssColor(s);
        if (css && css.hex) return css.hex;
        var named = {
            red: "#ff0000", green: "#008000", blue: "#0000ff", yellow: "#ffff00",
            orange: "#ffa500", purple: "#800080", pink: "#ffc0cb", cyan: "#00ffff",
            magenta: "#ff00ff", teal: "#008080", lime: "#00ff00", indigo: "#4b0082",
            gold: "#ffd700", silver: "#c0c0c0", white: "#ffffff", black: "#000000",
            gray: "#808080", grey: "#808080", transparent: "transparent"
        };
        var low = s.toLowerCase();
        return named[low] || "";
    }

    function toImageUrl(rawPath) {
        if (!rawPath) return "";
        var s = String(rawPath).trim();
        if (s === "") return "";
        if (s.indexOf("file://") === 0) return s;
        if (s.indexOf("image://icon/") === 0) {
            var iconName = s.substring("image://icon/".length);
            var qIdx = iconName.indexOf("?");
            if (qIdx >= 0) iconName = iconName.substring(0, qIdx);
            if (IconResolver.ready && !IconResolver.hasIcon(iconName)) {
                return "";
            }
            return s;
        }
        if (s.indexOf("image://") === 0) return s;
        if (s.indexOf("~/") === 0) {
            var home = Quickshell.env("HOME") || "";
            if (home !== "") s = home + s.substring(1);
        }
        if (s.indexOf("/") === 0) return _encodeLocalFileUrl(s);
        if (root.customCwd !== "") return _encodeLocalFileUrl(root.customCwd.replace(/\/+$/, "") + "/" + s);
        return _encodeLocalFileUrl(s);
    }

    function resolveRowIconSource(rawIcon) {
        if (!rawIcon) return "";
        var s = String(rawIcon).trim();
        if (s === "") return "";
        if (s.indexOf("file://") === 0) return s;
        if (s.indexOf("image://icon/") === 0) {
            var iconName = s.substring("image://icon/".length);
            var qIdx = iconName.indexOf("?");
            if (qIdx >= 0) iconName = iconName.substring(0, qIdx);
            if (IconResolver.ready && !IconResolver.hasIcon(iconName)) {
                return "";
            }
            return s;
        }
        if (s.indexOf("image://") === 0) return s;
        if (s.indexOf("~/") === 0) {
            var home = Quickshell.env("HOME") || "";
            if (home !== "") s = home + s.substring(1);
        }
        if (s.indexOf("/") === 0) return _encodeLocalFileUrl(s);
        var low = s.toLowerCase();
        if (low.endsWith(".svg") || low.endsWith(".png") || low.endsWith(".jpg") || low.endsWith(".jpeg") || low.endsWith(".webp") || low.endsWith(".ico")) {
            return Theme.iconsPath + s;
        }
        if (IconResolver.ready) {
            var cands = IconResolver.candidates(s);
            if (cands && cands.length > 0) return cands[0];
        }
        return Theme.iconsPath + s + ".svg";
    }

    function _parseIndexSpec(specStr) {
        var map = {};
        if (!specStr) return map;
        var count = 0;
        var tokens = String(specStr).split(",");
        for (var i = 0; i < tokens.length && count < root._maxCustomItems; i++) {
            var tok = tokens[i].trim();
            if (tok === "") continue;
            var dash = tok.indexOf("-");
            if (dash > 0) {
                var startIdx = parseInt(tok.substring(0, dash).trim(), 10);
                var endIdx = parseInt(tok.substring(dash + 1).trim(), 10);
                if (!isNaN(startIdx) && !isNaN(endIdx)) {
                    var lo = Math.max(0, Math.min(startIdx, endIdx));
                    var hi = Math.min(root._maxCustomItems - 1, Math.max(startIdx, endIdx));
                    for (var idx = lo; idx <= hi && (idx - lo) < 10000 && count < root._maxCustomItems; idx++) {
                        if (!map[idx]) { map[idx] = true; count++; }
                    }
                }
            } else {
                var single = parseInt(tok, 10);
                if (!isNaN(single) && single >= 0 && single < root._maxCustomItems) {
                    if (!map[single]) { map[single] = true; count++; }
                }
            }
        }
        return map;
    }

    function parseLine(line) {
        if (root.itemSep === "\n" && line.endsWith("\r")) {
            line = line.slice(0, -1);
        }
        if (line.length > root._maxLineLen) {
            line = line.substring(0, root._maxLineLen);
        }
        var nulIdx = line.indexOf("\u0000");
        var baseLine = nulIdx >= 0 ? line.substring(0, nulIdx) : line;
        var metaSuffix = nulIdx >= 0 ? line.substring(nulIdx + 1) : "";

        var icon = "", iconColor = "", display = "", value = "", imgPath = "", isImage = false;
        var subtitle = "", badge = "", badgeColor = "", preview = "", meta = "", info = "";
        var active = false, urgent = false, nonselectable = false;
        var parsedFromJson = false;

        if (root.jsonRows) {
            var trimmedJson = baseLine.trim();
            if (trimmedJson.length > 0 && trimmedJson.charAt(0) === "{") {
                try {
                    var obj = JSON.parse(trimmedJson);
                    if (obj && typeof obj === "object" && !Array.isArray(obj)) {
                        parsedFromJson = true;
                        display = (obj.display !== undefined && obj.display !== null) ? String(obj.display)
                            : ((obj.name !== undefined && obj.name !== null) ? String(obj.name)
                            : ((obj.title !== undefined && obj.title !== null) ? String(obj.title)
                            : ((obj.value !== undefined && obj.value !== null) ? String(obj.value) : "")));
                        value = (obj.value !== undefined && obj.value !== null) ? String(obj.value) : display;
                        subtitle = obj.subtitle !== undefined && obj.subtitle !== null ? String(obj.subtitle) : "";
                        badge = obj.badge !== undefined && obj.badge !== null ? String(obj.badge) : "";
                        badgeColor = obj.badgeColor !== undefined && obj.badgeColor !== null ? String(obj.badgeColor) : "";
                        icon = obj.icon !== undefined && obj.icon !== null ? String(obj.icon) : "";
                        iconColor = obj.iconColor !== undefined && obj.iconColor !== null ? String(obj.iconColor) : "";
                        imgPath = obj.imgPath !== undefined && obj.imgPath !== null ? String(obj.imgPath) : "";
                        isImage = obj.isImage !== undefined ? envBool(obj.isImage) : (imgPath !== "");
                        preview = obj.preview !== undefined && obj.preview !== null ? String(obj.preview) : "";
                        meta = obj.meta !== undefined && obj.meta !== null ? String(obj.meta) : "";
                        info = obj.info !== undefined && obj.info !== null ? String(obj.info) : "";
                        active = envBool(obj.active);
                        urgent = envBool(obj.urgent);
                        nonselectable = envBool(obj.nonselectable);
                    }
                } catch (e) {
                    parsedFromJson = false;
                }
            }
        }

        if (!parsedFromJson) {
            var parts = displaySep !== "" ? baseLine.split(displaySep) : [baseLine];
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
        }

        if (metaSuffix !== "") {
            var kv = metaSuffix.split("\u001f");
            for (var k = 0; k + 1 < kv.length; k += 2) {
                var mKey = kv[k].trim().toLowerCase();
                var mVal = kv[k + 1];
                if (mKey === "icon") {
                    var mIconParts = String(mVal).split("::");
                    icon = mIconParts[0];
                    if (mIconParts.length > 1) iconColor = mIconParts[1];
                } else if (mKey === "info") {
                    info = String(mVal);
                } else if (mKey === "meta") {
                    meta = String(mVal);
                } else if (mKey === "nonselectable") {
                    nonselectable = envBool(mVal);
                } else if (mKey === "active") {
                    active = envBool(mVal);
                } else if (mKey === "urgent") {
                    urgent = envBool(mVal);
                } else if (mKey === "preview") {
                    preview = String(mVal);
                } else if (mKey === "subtitle") {
                    subtitle = String(mVal);
                } else if (mKey === "badge") {
                    badge = String(mVal);
                } else if (mKey === "badge-color") {
                    badgeColor = String(mVal);
                }
            }
        }

        iconColor = _safeColor(iconColor);
        badgeColor = _safeColor(badgeColor);

        var cDisplay = cleanText(display);
        var cSubtitle = cleanText(subtitle);
        var cMeta = cleanText(meta);
        var searchParts = [];
        if (cDisplay !== "") searchParts.push(cDisplay);
        if (cSubtitle !== "") searchParts.push(cSubtitle);
        if (cMeta !== "") searchParts.push(cMeta);

        return {
            icon: icon,
            iconColor: iconColor,
            display: display,
            subtitle: subtitle,
            badge: badge,
            badgeColor: badgeColor,
            cleanDisplay: cDisplay,
            cleanSubtitle: cSubtitle,
            cleanMeta: cMeta,
            searchText: searchParts.join(" "),
            value: value,
            meta: meta,
            info: info,
            preview: preview,
            isImage: isImage,
            imgPath: imgPath,
            active: active,
            urgent: urgent,
            nonselectable: nonselectable,
            origIndex: 0
        };
    }

    function parseProtocolHeader(headerContent) {
        var sepIdx = headerContent.indexOf("\u001f");
        if (sepIdx < 0) return;
        var option = headerContent.substring(0, sepIdx).trim().toLowerCase();
        var value = headerContent.substring(sepIdx + 1);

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
        } else if (option === "active") {
            _headerActiveIndices = _parseIndexSpec(value);
        } else if (option === "urgent") {
            _headerUrgentIndices = _parseIndexSpec(value);
        } else if (option === "keep-selection") {
            _rofiKeepSelection = envBool(value);
        } else if (option === "selected-row" || option === "new-selection") {
            var sr = parseInt(String(value).trim(), 10);
            if (!isNaN(sr) && sr >= 0) _pendingSelectedRow = sr;
        } else if (option === "data") {
            rofiData = value;
        } else if (option === "layout") {
            var lay = String(value).trim().toLowerCase();
            if (lay === "list" || lay === "grid") layoutMode = lay;
        } else if (option === "columns") {
            var cols = parseInt(String(value).trim(), 10);
            if (!isNaN(cols)) gridColumns = Math.max(2, Math.min(8, cols));
        } else if (option === "preview-cmd") {
            previewCmd = value;
        } else if (option === "back-cmd") {
            backCmd = value;
        }
    }

    function _syncHeaderFlagsToItems(items) {
        if (!items || items.length === 0) return;
        for (var i = 0; i < items.length; i++) {
            if (_headerActiveIndices[i]) items[i].active = true;
            if (_headerUrgentIndices[i]) items[i].urgent = true;
        }
    }

    function pushItem(line) {
        if (!root._sessionOpen || root._destroyed || line === "") return;
        if (line.charCodeAt(0) === 0) {
            parseProtocolHeader(line.substring(1));
            return;
        }
        if (root.itemSep === "\n" && line.endsWith("\r")) {
            line = line.slice(0, -1);
            if (line === "") return;
        }
        if (allItems.length >= root._maxCustomItems) return;
        if (line.length > root._maxLineLen) line = line.substring(0, root._maxLineLen);
        _rawLines.push(line);
        var it = parseLine(line);
        it.origIndex = allItems.length;
        if (_headerActiveIndices[it.origIndex]) it.active = true;
        if (_headerUrgentIndices[it.origIndex]) it.urgent = true;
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

    function flushLoadedItems(preserveSelection, prevValue, prevIndex) {
        _syncHeaderFlagsToItems(allItems);
        allItemsChanged();
        if (execSearchCmd !== "") {
            filteredItems = allItems.slice();
            filteredItemsChanged();
            _applyPostFilterSelection(preserveSelection, prevValue, prevIndex);
        } else {
            var qText = (shell && shell.searchInput) ? shell.searchInput.text : "";
            if (qText.trim() === "") {
                filteredItems = allItems.slice();
                filteredItemsChanged();
                _applyPostFilterSelection(preserveSelection, prevValue, prevIndex);
            } else {
                filterItems(qText, preserveSelection, prevValue, prevIndex);
            }
        }
    }

    function _finalizeLoadedItems(seqCheck, preserveSelection, prevValue, prevIndex) {
        if (!root._sessionOpen || root._destroyed || root.isFadingOut || (seqCheck !== undefined && seqCheck !== root._loadSeq)) return;
        flushLoadedItems(preserveSelection, prevValue, prevIndex);
        root.listLoadComplete = true;
        root.resultsHeight = root.calculateResultsHeight();
        root._holdingBodyHeight = false;
        holdBodyHeightTimer.stop();
        root.activeOpacity = 1.0;
        root._updatePreviewForCurrentItem();
        if (root.autoSelect && root.filteredItems.length === 1 && root.customFormat !== "f" && !root.filteredItems[0].nonselectable) {
            root.selectedIndex = 0;
            var seq = root._loadSeq;
            Qt.callLater(function() {
                if (root._sessionOpen && root._ownsShell && root._loadSeq === seq) {
                    root.launchSelected();
                }
            });
        }
    }

    function reparseAll() {
        if (_rawLines.length === 0) return;
        var newItems = [];
        for (var i = 0; i < _rawLines.length; i++) {
            var it = parseLine(_rawLines[i]);
            it.origIndex = i;
            if (_headerActiveIndices[i]) it.active = true;
            if (_headerUrgentIndices[i]) it.urgent = true;
            newItems.push(it);
        }
        allItems = newItems;
        flushLoadedItems();
    }

    onImagesInRowsChanged: if (!root._suppressReparse) reparseAll()
    onIconsInRowsChanged:  if (!root._suppressReparse) reparseAll()
    onDisplaySepChanged:   if (!root._suppressReparse) reparseAll()
    onJsonRowsChanged:     if (!root._suppressReparse) reparseAll()
    onIgnoreAccentsChanged: if (!root._suppressReparse) reparseAll()

    // ── Procesos de carga, búsqueda, stdin, polling, preview y validación ─────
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
                root._finalizeLoadedItems(listProc.activeSeq);
            }
        }
    }

    Process {
        id: stdinProc
        property int activeSeq: 0
        running: false
        stdout: SplitParser {
            splitMarker: root.itemSep
            onRead: line => {
                if (!root._sessionOpen || root._destroyed || root.isFadingOut || stdinProc.activeSeq !== root._loadSeq) return;
                root.pushItem(line);
            }
        }
        onRunningChanged: {
            if (!running) {
                root._pendingTempStdinFile = "";
                root._deleteTempStdinAfterRead = false;
                root._finalizeLoadedItems(stdinProc.activeSeq);
            }
        }
    }

    Process {
        id: bgListProc
        property int activeSeq: 0
        property var _lines: []
        property int _lastExitCode: 0
        property bool _preserveSelection: true
        property string _prevVal: ""
        property int _prevIdx: 0
        running: false
        onStarted: bgListProc._lastExitCode = 0
        onExited: (code, status) => { bgListProc._lastExitCode = code; }
        stdout: SplitParser {
            splitMarker: root.itemSep
            onRead: line => {
                if (!root._sessionOpen || root._destroyed || root.isFadingOut || bgListProc.activeSeq !== root._loadSeq) return;
                if (line !== "" && bgListProc._lines.length < root._maxCustomItems) bgListProc._lines.push(line);
            }
        }
        onRunningChanged: {
            if (!running) {
                var lines = bgListProc._lines;
                bgListProc._lines = [];
                if (!root._sessionOpen || !root._ownsShell || root._destroyed || root.isFadingOut || bgListProc.activeSeq !== root._loadSeq) return;
                if (bgListProc._lastExitCode !== 0 && lines.length === 0) return;
                var curIdx = root.selectedIndex;
                var av = root._activeView();
                if (av && av.mouseNavActive && av.hoveredIndex >= 0 && av.hoveredIndex < root.filteredItems.length && !root.filteredItems[av.hoveredIndex].nonselectable) {
                    curIdx = av.hoveredIndex;
                }
                var curVal = (curIdx >= 0 && curIdx < root.filteredItems.length) ? root.filteredItems[curIdx].value : bgListProc._prevVal;
                root._swapItemsAtomically(lines, bgListProc._preserveSelection, curVal, curIdx >= 0 ? curIdx : bgListProc._prevIdx);
            }
        }
    }

    Process {
        id: rofiScriptProc
        property int activeSeq: 0
        property var _lines: []
        property int _lastExitCode: 0
        property string _pendingStatus: "selected"
        property string _pendingOutput: ""
        property int _pendingExitCode: 0
        property bool _closeAfter: true
        running: false
        onStarted: rofiScriptProc._lastExitCode = 0
        onExited: (code, status) => { rofiScriptProc._lastExitCode = code; }
        stdout: SplitParser {
            splitMarker: root.itemSep
            onRead: line => {
                if (!root._sessionOpen || root._destroyed || root.isFadingOut || rofiScriptProc.activeSeq !== root._loadSeq) return;
                if (line !== "" && rofiScriptProc._lines.length < root._maxCustomItems) rofiScriptProc._lines.push(line);
            }
        }
        onRunningChanged: {
            if (!running) {
                var lines = rofiScriptProc._lines;
                rofiScriptProc._lines = [];
                if (!root._sessionOpen || !root._ownsShell || root._destroyed || root.isFadingOut || rofiScriptProc.activeSeq !== root._loadSeq) return;
                if (lines.length > 0) {
                    var prevVal = (root.selectedIndex >= 0 && root.selectedIndex < root.filteredItems.length)
                        ? root.filteredItems[root.selectedIndex].value : "";
                    var prevIdx = root.selectedIndex;
                    root._headerActiveIndices = ({});
                    root._headerUrgentIndices = ({});
                    root._rofiKeepSelection = false;
                    root._pendingSelectedRow = -1;
                    root.selectedValues = [];
                    root.selectedEntries = [];
                    if (root.shell) {
                        root.shell.resetSearchInput();
                        root._activeSearchQuery = "";
                    }
                    root._swapItemsAtomically(lines, false, prevVal, prevIdx);
                    root.shell.focusInput();
                } else {
                    root._flushWaitSocketsPayload(rofiScriptProc._pendingStatus, rofiScriptProc._pendingOutput, rofiScriptProc._pendingExitCode);
                    root.closeLauncher();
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
                root._finalizeLoadedItems(searchProc.activeSeq);
            }
        }
    }

    Timer {
        id: previewTimeoutTimer
        interval: 8000
        repeat: false
        onTriggered: {
            if (previewProc.running) {
                previewProc.running = false;
            }
        }
    }

    Process {
        id: previewProc
        property int activeSeq: 0
        property var _buf: []
        property int _bufLen: 0
        property int _lastExitCode: 0
        property bool _truncatedByCap: false
        running: false
        onStarted: {
            previewProc._buf = [];
            previewProc._bufLen = 0;
            previewProc._lastExitCode = 0;
            previewProc._truncatedByCap = false;
            previewTimeoutTimer.restart();
        }
        stdout: SplitParser {
            onRead: line => {
                if (!root._sessionOpen || root._destroyed || root.isFadingOut || previewProc.activeSeq !== root._previewSeq) return;
                if (previewProc._bufLen >= 32768) return;
                var piece = String(line || "");
                var rem = 32768 - previewProc._bufLen;
                if (piece.length > rem) piece = piece.substring(0, rem);
                previewProc._buf.push(piece);
                previewProc._bufLen += piece.length + 1;
                if (previewProc._bufLen >= 32768) {
                    previewProc._truncatedByCap = true;
                    previewProc.running = false;
                }
            }
        }
        onExited: (code, status) => {
            previewProc._lastExitCode = code;
        }
        onRunningChanged: {
            if (!running) {
                previewTimeoutTimer.stop();
                var joined = previewProc._buf.join("\n");
                var wasCapped = previewProc._truncatedByCap;
                var ec = previewProc._lastExitCode;
                previewProc._buf = [];
                previewProc._bufLen = 0;
                if (!root._sessionOpen || root._destroyed || root.isFadingOut || previewProc.activeSeq !== root._previewSeq) return;
                if (ec === 0 || wasCapped) {
                    root._applyPreviewOutput(joined);
                } else {
                    root._clearPreviewContent();
                }
            }
        }
    }

    Timer {
        id: previewDebounce
        repeat: false
        property string pendingValue: ""
        property string pendingInfo: ""
        property int pendingSeq: 0
        onTriggered: {
            if (!root._sessionOpen || !root._ownsShell || root._destroyed || root.isFadingOut) return;
            if (pendingSeq !== root._previewSeq) return;
            root._spawnPreviewProc(pendingValue, pendingInfo, pendingSeq);
        }
    }

    Timer {
        id: validateTimeoutTimer
        interval: 8000
        repeat: false
        onTriggered: {
            if (validateProc.running) {
                validateProc.running = false;
            }
        }
    }

    Process {
        id: validateProc
        property int activeSeq: 0
        property int validateSeq: 0
        property string _pendingText: ""
        property string _pendingCmd: ""
        property int _pendingKeyNum: 0
        property bool _pendingIsNoMatch: false
        running: false
        onStarted: validateTimeoutTimer.restart()
        stderr: StdioCollector {
            id: validateStderr
        }
        onExited: (code, status) => {
            validateTimeoutTimer.stop();
            if (!root._sessionOpen || !root._ownsShell || root._destroyed
                || validateProc.activeSeq !== root._loadSeq
                || validateProc.validateSeq !== root._validateSeq) return;
            if (code === 0) {
                if (root.shell) root.shell.inputError = false;
                if (root._showingValidationError) {
                    root.mesgText = root._savedMesgText;
                    root._showingValidationError = false;
                }
                root._executeTextSubmission(
                    validateProc._pendingText,
                    validateProc._pendingCmd,
                    validateProc._pendingKeyNum,
                    validateProc._pendingIsNoMatch
                );
            } else {
                if (root.shell) root.shell.inputError = true;
                var errTxt = (validateStderr.text || "").trim();
                if (!root._showingValidationError) {
                    root._savedMesgText = root.mesgText;
                }
                root._showingValidationError = true;
                root.mesgText = errTxt !== "" ? errTxt.split("\n")[0] : "Entrada no válida";
                if (root.shell) root.shell.focusInput();
            }
        }
    }

    Timer {
        id: refreshDelayTimer
        interval: 120
        repeat: false
        property int activeSeq: 0
        onTriggered: {
            if (root._sessionOpen && root._ownsShell && !root._destroyed && activeSeq === root._loadSeq) {
                root.reloadList(true);
            }
        }
    }

    Timer {
        id: pollTimer
        interval: Math.max(500, root.pollMs)
        repeat: true
        running: root._windowVisible && root._ownsShell && root._sessionOpen && !root._destroyed && !root.isFadingOut && root.pollMs >= 500 && root.customListCmd !== "" && root.execSearchCmd === ""
        onTriggered: root.reloadList(true, true)
    }

    Timer {
        id: filterDebounce
        repeat: false
        onTriggered: root.filterItems(shell.searchInput.text)
    }

    FileView {
        id: historyFileView
        path: (root.historyFile !== "" && root.customFormat === "f" && !root.passwordMode && root._sessionOpen) ? root.historyFile : ""
        preload: true
        watchChanges: false
        printErrors: false
        onLoaded: root._loadHistoryFromText(text() || "")
        onLoadFailed: root._historyItems = []
    }

    function _loadHistoryFromText(raw) {
        var lines = String(raw || "").split("\n");
        var list = [];
        var seen = {};
        for (var i = lines.length - 1; i >= 0 && list.length < 100; i--) {
            var s = lines[i].trim();
            if (s !== "" && !seen[s]) {
                seen[s] = true;
                list.push(s);
            }
        }
        root._historyItems = list;
        root._historyIndex = -1;
    }

    function _appendHistory(entry) {
        if (root.historyFile === "" || root.customFormat !== "f" || root.passwordMode) return;
        var clean = String(entry || "").replace(/[\r\n]+/g, " ").trim();
        if (clean === "") return;
        var next = [clean];
        for (var i = 0; i < root._historyItems.length && next.length < 100; i++) {
            if (root._historyItems[i] !== clean) next.push(root._historyItems[i]);
        }
        root._historyItems = next;
        root._historyIndex = -1;
        var serialized = next.slice().reverse().join("\n") + "\n";
        root._lastHistorySelfWriteMs = Date.now();
        try {
            historyFileView.setText(serialized);
        } catch (e) {
            Quickshell.execDetached(["/bin/sh", "-c",
                "mkdir -p \"$(dirname \"$1\")\" && _f=$(mktemp \"$1.XXXXXX\") && printf '%s' \"$0\" > \"$_f\" && mv -f \"$_f\" \"$1\"",
                serialized, root.historyFile]);
        }
    }

    function _navigateHistory(delta) {
        if (!root.shell || !root.shell.searchInput) return;
        var list = root._historyItems;
        if (!list || list.length === 0) return;
        if (delta < 0) {
            if (root._historyIndex === -1) {
                root._historyDraft = root.shell.searchInput.text;
                root._historyIndex = 0;
            } else if (root._historyIndex < list.length - 1) {
                root._historyIndex++;
            } else {
                return;
            }
            root._suppressHistoryReset = true;
            root.shell.searchInput.text = list[root._historyIndex];
            root.shell.searchInput.cursorPosition = root.shell.searchInput.text.length;
            root._suppressHistoryReset = false;
        } else {
            if (root._historyIndex === -1) return;
            root._suppressHistoryReset = true;
            if (root._historyIndex > 0) {
                root._historyIndex--;
                root.shell.searchInput.text = list[root._historyIndex];
            } else {
                root._historyIndex = -1;
                root.shell.searchInput.text = root._historyDraft;
            }
            root.shell.searchInput.cursorPosition = root.shell.searchInput.text.length;
            root._suppressHistoryReset = false;
        }
    }

    function _withRofiEnv(cmdArgs, retv, infoStr) {
        var envPrefix = ["env"];
        if (retv !== undefined && retv !== null && String(retv) !== "") {
            envPrefix.push("ROFI_RETV=" + String(retv));
        }
        envPrefix.push("ROFI_INFO=" + (infoStr !== undefined && infoStr !== null ? String(infoStr) : ""));
        envPrefix.push("ROFI_DATA=" + (root.rofiData !== undefined && root.rofiData !== null ? String(root.rofiData) : ""));
        return envPrefix.concat(cmdArgs);
    }

    function _buildListCommand(cmdStr) {
        var cdPart = customCwd !== "" ? ("if [ -n \"$1\" ]; then cd \"$1\" 2>/dev/null || true; fi; ") : "";
        var base = ["/bin/sh", "-c",
            cdPart +
            "_f=$(mktemp \"${2:-/tmp}/qs-list-XXXXXX.sh\") || exit 1; " +
            "trap 'rm -f -- \"$_f\"' EXIT INT TERM HUP; " +
            "printf '%s' \"$0\" > \"$_f\" && sh \"$_f\" </dev/null",
            cmdStr, customCwd, _xdgDir];
        return _withRofiEnv(base, "0", "");
    }

    function _clearPreviewContent() {
        root._previewImageSource = "";
        root._previewTextContent = "";
        root._previewEffectiveMode = "text";
    }

    function _applyPreviewOutput(raw) {
        var s = raw !== undefined && raw !== null ? String(raw) : "";
        if (s.length > 32768) s = s.substring(0, 32768);
        var trimmed = s.trim();
        if (trimmed === "") {
            _clearPreviewContent();
            return;
        }

        var modeSetting = root.previewMode;
        if (modeSetting === "image") {
            var pImg = trimmed.indexOf("image:") === 0 ? trimmed.substring(6).trim() : trimmed;
            root._previewEffectiveMode = "image";
            root._previewImageSource = root.toImageUrl(pImg);
            root._previewTextContent = "";
        } else if (modeSetting === "richtext") {
            root._previewEffectiveMode = "richtext";
            root._previewTextContent = s.indexOf("richtext:") === 0 ? s.substring(9) : s;
            root._previewImageSource = "";
        } else if (modeSetting === "text") {
            root._previewEffectiveMode = "text";
            root._previewTextContent = s;
            root._previewImageSource = "";
        } else {
            if (trimmed.indexOf("image:") === 0) {
                var imgPathPart = trimmed.substring(6).trim();
                root._previewEffectiveMode = "image";
                root._previewImageSource = root.toImageUrl(imgPathPart);
                root._previewTextContent = "";
            } else if (trimmed.indexOf("\n") === -1
                       && (trimmed.indexOf("/") === 0 || trimmed.indexOf("file://") === 0 || trimmed.indexOf("~/") === 0 || trimmed.indexOf(" ") === -1)
                       && /\.(png|jpe?g|webp|gif|svg)$/i.test(trimmed)) {
                root._previewEffectiveMode = "image";
                root._previewImageSource = root.toImageUrl(trimmed);
                root._previewTextContent = "";
            } else if (trimmed.indexOf("richtext:") === 0) {
                root._previewEffectiveMode = "richtext";
                root._previewTextContent = s.indexOf("richtext:") === 0 ? s.substring(9) : trimmed.substring(9);
                root._previewImageSource = "";
            } else {
                root._previewEffectiveMode = "text";
                root._previewTextContent = s;
                root._previewImageSource = "";
            }
        }
    }

    function _spawnPreviewProc(itemVal, itemInfo, seq) {
        if (!root._sessionOpen || !root._ownsShell || root._destroyed || root.previewCmd === "") return;
        if (previewProc.running) previewProc.running = false;
        previewProc.activeSeq = seq;
        previewProc.command = _withRofiEnv(
            _buildStdinPayloadCommand(itemVal, root.previewCmd, true, true),
            "0",
            itemInfo || ""
        );
        previewProc.running = true;
    }

    function _updatePreviewForCurrentItem() {
        previewDebounce.stop();
        root._previewSeq++;
        var seq = root._previewSeq;
        if (previewProc.running) previewProc.running = false;

        if (!root._sessionOpen || !root._ownsShell || root._destroyed || root.isFadingOut
            || root.customFormat === "f" || root.filteredItems.length === 0
            || root.selectedIndex < 0 || root.selectedIndex >= root.filteredItems.length) {
            root._currentItemHasStaticPreview = false;
            root._previewTitle = "";
            root._previewSubtitle = "";
            _clearPreviewContent();
            return;
        }

        var item = root.filteredItems[root.selectedIndex];
        root._previewTitle = item.display || "";
        root._previewSubtitle = item.subtitle || "";
        var staticPrev = (item.preview !== undefined && item.preview !== null) ? String(item.preview) : "";
        if (staticPrev !== "") {
            root._currentItemHasStaticPreview = true;
            _applyPreviewOutput(staticPrev);
            return;
        }

        root._currentItemHasStaticPreview = false;
        if (root.previewCmd !== "") {
            if (root.previewDebounceMs <= 0) {
                _spawnPreviewProc(item.value || "", item.info || "", seq);
            } else {
                previewDebounce.pendingValue = item.value || "";
                previewDebounce.pendingInfo = item.info || "";
                previewDebounce.pendingSeq = seq;
                previewDebounce.interval = root.previewDebounceMs;
                previewDebounce.restart();
            }
        } else {
            _clearPreviewContent();
        }
    }

    onSelectedIndexChanged: {
        var av = root._activeView();
        if (av && root.selectedIndex >= 0 && av.currentIndex !== root.selectedIndex) {
            av.currentIndex = root.selectedIndex;
        }
        if (root._sessionOpen && root._ownsShell) {
            root._updatePreviewForCurrentItem();
        }
    }

    function _activeView() {
        return root.isGridLayout ? gridViewLoader.item : resultsList;
    }

    function _registerNavKey() {
        var v = _activeView();
        if (v && typeof v.registerNavKey === "function") {
            v.registerNavKey();
        }
    }

    function _resetMouseNav() {
        var v = _activeView();
        if (v && typeof v.resetMouseNav === "function") {
            v.resetMouseNav();
        }
        if (resultsList) resultsList.mouseNavActive = false;
    }

    function _firstSelectableIndex() {
        for (var i = 0; i < root.filteredItems.length; i++) {
            if (!root.filteredItems[i].nonselectable) return i;
        }
        return -1;
    }

    function _lastSelectableIndex() {
        for (var i = root.filteredItems.length - 1; i >= 0; i--) {
            if (!root.filteredItems[i].nonselectable) return i;
        }
        return -1;
    }

    function _findNearestSelectableIndex(targetIdx, preferredDir) {
        var n = root.filteredItems.length;
        if (n === 0) return -1;
        var clamped = Math.max(0, Math.min(n - 1, targetIdx));
        if (!root.filteredItems[clamped].nonselectable) return clamped;
        var dir = preferredDir >= 0 ? 1 : -1;
        for (var off = 1; off < n; off++) {
            var fwd = clamped + dir * off;
            if (fwd >= 0 && fwd < n && !root.filteredItems[fwd].nonselectable) return fwd;
            var bwd = clamped - dir * off;
            if (bwd >= 0 && bwd < n && !root.filteredItems[bwd].nonselectable) return bwd;
        }
        return -1;
    }

    function _moveSelectionBy(delta) {
        var n = root.filteredItems.length;
        if (n === 0 || delta === 0) return;
        var cur = root.selectedIndex;
        if (cur < 0 || cur >= n) {
            root.selectedIndex = delta > 0 ? _firstSelectableIndex() : _lastSelectableIndex();
            return;
        }
        if (Math.abs(delta) === 1) {
            var idx = cur;
            for (var step = 0; step < n; step++) {
                idx = (idx + delta + n) % n;
                if (!root.filteredItems[idx].nonselectable) {
                    root.selectedIndex = idx;
                    return;
                }
            }
            return;
        }
        var cols = Math.max(1, root.gridColumns);
        var cand = cur + delta;
        if (cand < 0) {
            var colUp = cur % cols;
            var lastRow = Math.floor((n - 1) / cols);
            cand = lastRow * cols + colUp;
            if (cand >= n) cand -= cols;
            if (cand < 0) cand = n - 1;
        } else if (cand >= n) {
            cand = cur % cols;
        }
        var resolved = _findNearestSelectableIndex(cand, delta);
        if (resolved >= 0) root.selectedIndex = resolved;
    }

    function _moveSelectionPage(dir) {
        var n = root.filteredItems.length;
        if (n === 0) return;
        var pageStep = root.customLines;
        if (root.isGridLayout) {
            var viewH = resultsClipping.height > 0 ? resultsClipping.height : (root.gridCellHeight * 4);
            var visRows = Math.max(1, Math.floor(viewH / Math.max(1, root.gridCellHeight)));
            pageStep = visRows * root.gridColumns;
        }
        var cur = root.selectedIndex < 0 ? 0 : root.selectedIndex;
        var target = Math.max(0, Math.min(n - 1, cur + dir * pageStep));
        var resolved = _findNearestSelectableIndex(target, -dir);
        if (resolved >= 0) root.selectedIndex = resolved;
    }

    function _applyPostFilterSelection(preserveSelection, prevValue, prevIndex) {
        if (root.customFormat === "f") {
            root.selectedIndex = -1;
            return;
        }
        var n = root.filteredItems.length;
        if (n === 0) {
            root.selectedIndex = -1;
            return;
        }
        if (root._pendingSelectedRow >= 0) {
            var sr = Math.max(0, Math.min(n - 1, root._pendingSelectedRow));
            root._pendingSelectedRow = -1;
            root.selectedIndex = _findNearestSelectableIndex(sr, 1);
            return;
        }
        if (preserveSelection) {
            var actView = root._activeView();
            if (actView && actView.mouseNavActive && actView.hoveredIndex >= 0 && actView.hoveredIndex < n && !root.filteredItems[actView.hoveredIndex].nonselectable) {
                root.selectedIndex = actView.hoveredIndex;
                return;
            }
            if (prevValue !== undefined && prevValue !== null && prevValue !== "") {
                for (var i = 0; i < n; i++) {
                    if (root.filteredItems[i].value === prevValue && !root.filteredItems[i].nonselectable) {
                        root.selectedIndex = i;
                        return;
                    }
                }
            }
            if (prevIndex !== undefined && prevIndex >= 0) {
                var clamped = Math.max(0, Math.min(n - 1, prevIndex));
                root.selectedIndex = _findNearestSelectableIndex(clamped, -1);
                return;
            }
        }
        root.selectedIndex = _firstSelectableIndex();
    }

    function _swapItemsAtomically(lines, preserveSelection, prevValue, prevIndex) {
        root._headerActiveIndices = ({});
        root._headerUrgentIndices = ({});
        var newRaw = [];
        var newItems = [];
        for (var i = 0; i < lines.length && newItems.length < root._maxCustomItems; i++) {
            var line = lines[i];
            if (!line || line === "") continue;
            if (line.charCodeAt(0) === 0) {
                parseProtocolHeader(line.substring(1));
                continue;
            }
            if (root.itemSep === "\n" && line.endsWith("\r")) {
                line = line.slice(0, -1);
                if (line === "") continue;
            }
            if (line.length > root._maxLineLen) line = line.substring(0, root._maxLineLen);
            newRaw.push(line);
            var it = parseLine(line);
            it.origIndex = newItems.length;
            newItems.push(it);
        }
        _syncHeaderFlagsToItems(newItems);
        root._suppressScrollReset = true;
        root._suppressReparse = true;
        root._rawLines = newRaw;
        root.allItems = newItems;
        root._suppressReparse = false;
        flushLoadedItems(Boolean(preserveSelection || root._rofiKeepSelection), prevValue, prevIndex);
        root.listLoadComplete = true;
        root.resultsHeight = root.calculateResultsHeight();
        root._holdingBodyHeight = false;
        holdBodyHeightTimer.stop();
        root.activeOpacity = 1.0;
        root._updatePreviewForCurrentItem();
        Qt.callLater(function() {
            root._suppressScrollReset = false;
            var v = root._activeView();
            if (v) {
                if (root.selectedIndex >= 0 && v.currentIndex !== root.selectedIndex) {
                    v.currentIndex = root.selectedIndex;
                }
                if (typeof v.ensureIndexVisible === "function") {
                    v.ensureIndexVisible(root.selectedIndex, true);
                }
            }
        });
    }

    function reloadList(preserveSelection, background) {
        if (!root._sessionOpen || !root._ownsShell || root._destroyed) return;
        if (root.execSearchCmd !== "") {
            var q = (root.shell && root.shell.searchInput) ? root.shell.searchInput.text : "";
            root.filterItems(q);
            return;
        }
        if (root.customListCmd === "") return;
        if (listProc.running || bgListProc.running) return;

        var curIdx = root.selectedIndex;
        var curVal = (curIdx >= 0 && curIdx < root.filteredItems.length) ? root.filteredItems[curIdx].value : "";
        bgListProc._lines = [];
        bgListProc._preserveSelection = (preserveSelection !== false);
        bgListProc._prevVal = curVal;
        bgListProc._prevIdx = curIdx;
        bgListProc.activeSeq = root._loadSeq;
        bgListProc.command = _buildListCommand(root.customListCmd);
        bgListProc.running = true;
    }

    function calculateItemScore(item, tokens) {
        var score = 0;
        var display = (item && item.cleanDisplay !== undefined) ? item.cleanDisplay : cleanText(item.display || "");
        var target = (item && item.searchText !== undefined && item.searchText !== "") ? item.searchText : display;

        for (var t = 0; t < tokens.length; t++) {
            var token = tokens[t];
            if (token === "") continue;

            var dispIdx = display.indexOf(token);
            var exactIdx = target.indexOf(token);
            if (dispIdx === 0) {
                score += 1200 - display.length;
            } else if (exactIdx === 0) {
                score += 1000 - target.length;
            } else if (exactIdx > 0 && matchMode !== "prefix") {
                score += 500 - exactIdx - target.length + (dispIdx >= 0 ? 150 : 0);
            } else if (matchMode === "fuzzy") {
                var tokenScore = 0;
                var needleIdx = 0;
                var lastMatchIdx = -1;
                var firstMatchIdx = -1;
                var consecutiveCount = 0;

                for (var j = 0; j < target.length && needleIdx < token.length; j++) {
                    if (target.charAt(j) === token.charAt(needleIdx)) {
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
                        if (j === 0 || target.charAt(j - 1) === ' ' || target.charAt(j - 1) === '/' || target.charAt(j - 1) === '-' || target.charAt(j - 1) === '_') {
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
                    score += tokenScore + (dispIdx >= 0 ? 100 : 0);
                } else {
                    return -1;
                }
            } else {
                return -1;
            }
        }
        return score;
    }

    function filterItems(query, preserveSelection, prevValue, prevIndex) {
        _resetMouseNav();
        if (execSearchCmd !== "") {
            root._loadSeq++;
            if (listProc.running) listProc.running = false;
            if (searchProc.running) searchProc.running = false;
            root._suppressReparse = true;
            allItems = [];
            filteredItems = [];
            _rawLines = [];
            listLoadComplete = false;
            root._suppressReparse = false;
            allItemsChanged();
            filteredItemsChanged();
            searchProc.activeSeq = root._loadSeq;
            var cdPartS = customCwd !== "" ? ("if [ -n \"$2\" ]; then cd \"$2\" 2>/dev/null || true; fi; ") : "";
            var sCmd = ["/bin/sh", "-c", cdPartS + "eval \"$0\" </dev/null", execSearchCmd, query, customCwd];
            searchProc.command = _withRofiEnv(sCmd, "0", "");
            searchProc.running = true;
            selectedIndex = customFormat === "f" ? -1 : 0;
            return;
        }

        var q = cleanText(query);
        if (q.trim() === "") {
            filteredItems = allItems.slice();
            filteredItemsChanged();
            _applyPostFilterSelection(preserveSelection, prevValue, prevIndex);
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
            filteredItemsChanged();
            _applyPostFilterSelection(preserveSelection, prevValue, prevIndex);
        }

        if (autoSelect && listLoadComplete && filteredItems.length === 1 && customFormat !== "f" && !filteredItems[0].nonselectable) {
            selectedIndex = 0;
            Qt.callLater(launchSelected);
        }
    }

    function applyFormat(text) {
        if (customFormat === "q") return '"' + text.replace(/"/g, '\\"') + '"';
        if (customFormat === "e") return "'" + text.replace(/'/g, "'\\''") + "'";
        return text;
    }

    function _formatItemOutput(value, origIndex) {
        if (customFormat === "i") return String(origIndex);
        if (customFormat === "d") return String(origIndex + 1);
        return applyFormat(value);
    }

    function _cdPrefix() {
        return customCwd !== "" ? ("cd " + _singleQuote(customCwd) + " 2>/dev/null || true; ") : "";
    }

    function buildPosCommand(item, cmdStr) {
        var safeArgPos = Math.max(1, Math.min(64, root.argPosition));
        var sItem = item !== undefined && item !== null ? String(item) : "";
        if (sItem.length > 32768) sItem = sItem.substring(0, 32768);
        var cmd = ["/bin/sh", "-c", _cdPrefix() + "eval \"$0\" </dev/null", cmdStr];
        for (var j = 1; j < safeArgPos; j++) cmd.push("");
        cmd.push(sItem);
        return cmd;
    }

    function _buildStdinPayloadCommand(item, cmdStr, appendNewline, passFirstArg) {
        var s = item !== undefined && item !== null ? String(item) : "";
        var innerExec = passFirstArg ? "exec sh -c \"$1\" _ \"$0\"" : "exec sh -c \"$1\"";
        var hasNul = s.indexOf("\0") !== -1;
        if (!hasNul && s.length <= 32768) {
            var fmt = appendNewline ? "printf '%s\\n' \"$0\"" : "printf '%s' \"$0\"";
            return ["/bin/sh", "-c", _cdPrefix() + fmt + " | " + innerExec, s, cmdStr];
        }
        // Evitar E2BIG y preservación exacta de bytes NUL en payloads grandes / multi-selección
        var ops = [];
        var totalChars = 0;
        var maxChars = 1048576;
        var nulParts = hasNul ? s.split("\0") : [s];
        for (var pi = 0; pi < nulParts.length && totalChars < maxChars; pi++) {
            if (pi > 0) ops.push("z");
            var part = nulParts[pi];
            for (var off = 0; off < part.length && totalChars < maxChars; off += 16384) {
                var chunk = part.slice(off, Math.min(part.length, off + 16384));
                if (totalChars + chunk.length > maxChars) {
                    chunk = chunk.slice(0, maxChars - totalChars);
                }
                if (chunk !== "") {
                    ops.push("d", chunk);
                    totalChars += chunk.length;
                }
            }
        }
        var nlStmt = appendNewline ? "printf '\\n'; " : "";
        var firstPosArg = passFirstArg ? s.substring(0, 16384) : "";
        var streamScript = _cdPrefix()
            + "c=\"$1\"; f=\"$2\"; shift 3; "
            + "{ while [ \"$#\" -gt 0 ]; do "
            + "case \"$1\" in z) printf '\\0'; shift ;; d) printf '%s' \"$2\"; shift 2 ;; *) shift ;; esac; "
            + "done; " + nlStmt + "} | exec sh -c \"$c\" _ \"$f\"";
        return ["/bin/sh", "-c", streamScript, "_", cmdStr, firstPosArg].concat(ops);
    }

    function buildStdinCommand(item, cmdStr) {
        return _buildStdinPayloadCommand(item, cmdStr, true, false);
    }

    function buildStdinCommandRaw(item, cmdStr) {
        return _buildStdinPayloadCommand(item, cmdStr, root.outputSep !== "\0", false);
    }

    function toggleSelectionAt(idx) {
        if (!root.multiSelect || idx < 0 || idx >= root.filteredItems.length) return;
        var item = root.filteredItems[idx];
        if (!item || item.nonselectable) return;
        var vals = root.selectedValues.slice();
        var entries = root.selectedEntries.slice();
        var pos = vals.indexOf(item.value);
        if (pos === -1) {
            vals.push(item.value);
            entries.push({
                value: item.value,
                origIndex: item.origIndex !== undefined ? item.origIndex : idx,
                info: item.info || ""
            });
        } else {
            vals.splice(pos, 1);
            entries.splice(pos, 1);
        }
        root.selectedValues = vals;
        root.selectedEntries = entries;
        root.selectedValuesChanged();
    }

    function toggleSelectAll() {
        if (!root.multiSelect || root.filteredItems.length === 0) return;
        var selectable = [];
        for (var i = 0; i < root.filteredItems.length; i++) {
            var it = root.filteredItems[i];
            if (it && !it.nonselectable) selectable.push({ item: it, idx: i });
        }
        if (selectable.length === 0) return;

        var allSelected = true;
        for (var j = 0; j < selectable.length; j++) {
            if (root.selectedValues.indexOf(selectable[j].item.value) === -1) {
                allSelected = false;
                break;
            }
        }

        var vals = root.selectedValues.slice();
        var entries = root.selectedEntries.slice();
        if (allSelected) {
            for (var k = 0; k < selectable.length; k++) {
                var pos = vals.indexOf(selectable[k].item.value);
                if (pos !== -1) {
                    vals.splice(pos, 1);
                    entries.splice(pos, 1);
                }
            }
        } else {
            for (var m = 0; m < selectable.length; m++) {
                var sIt = selectable[m].item;
                if (vals.indexOf(sIt.value) === -1) {
                    vals.push(sIt.value);
                    entries.push({
                        value: sIt.value,
                        origIndex: sIt.origIndex !== undefined ? sIt.origIndex : selectable[m].idx,
                        info: sIt.info || ""
                    });
                }
            }
        }
        root.selectedValues = vals;
        root.selectedEntries = entries;
        root.selectedValuesChanged();
    }

    function _triggerBackCommand() {
        if (root.backCmd === "") return;
        Quickshell.execDetached(_withRofiEnv(buildStdinCommand("", root.backCmd), "0", ""));
    }

    function _startValidation(typedText, targetCmd, keyNum, isNoMatch) {
        if (validateProc.running) return;
        root._validateSeq++;
        validateProc.activeSeq = root._loadSeq;
        validateProc.validateSeq = root._validateSeq;
        validateProc._pendingText = typedText;
        validateProc._pendingCmd = targetCmd;
        validateProc._pendingKeyNum = keyNum;
        validateProc._pendingIsNoMatch = isNoMatch;
        validateProc.command = _withRofiEnv(buildStdinCommand(typedText, root.validateCmd), "0", "");
        validateProc.running = true;
    }

    function _dispatchSelectionExecution(payloadStr, cmdStr, keyNum, retv, infoStr, usePositionalArg, useRawStdin) {
        var shouldRefresh = (keyNum > 0) && (root.refreshOnKey || Boolean(root.keyCustomRefresh[keyNum]));
        var statusStr = keyNum > 0 ? "custom_key" : "selected";
        var exitCode = keyNum > 0 ? (9 + keyNum) : 0;

        if (root.rofiScriptMode && cmdStr !== "" && !shouldRefresh) {
            if (rofiScriptProc.running) rofiScriptProc.running = false;
            rofiScriptProc._lines = [];
            rofiScriptProc._pendingStatus = statusStr;
            rofiScriptProc._pendingOutput = payloadStr;
            rofiScriptProc._pendingExitCode = exitCode;
            rofiScriptProc._closeAfter = root.closeOnExec || ((root._waitSockets.length > 0 || root.printSelection) && root.customExecCmd === "");
            root._loadSeq++;
            rofiScriptProc.activeSeq = root._loadSeq;
            var scriptCmd = usePositionalArg
                ? buildPosCommand(payloadStr, cmdStr)
                : (useRawStdin ? buildStdinCommandRaw(payloadStr, cmdStr) : buildStdinCommand(payloadStr, cmdStr));
            rofiScriptProc.command = _withRofiEnv(scriptCmd, retv, infoStr);
            rofiScriptProc.running = true;
            return;
        }

        if (cmdStr !== "") {
            var execCmd = usePositionalArg
                ? buildPosCommand(payloadStr, cmdStr)
                : (useRawStdin ? buildStdinCommandRaw(payloadStr, cmdStr) : buildStdinCommand(payloadStr, cmdStr));
            Quickshell.execDetached(_withRofiEnv(execCmd, retv, infoStr));
        }

        if (shouldRefresh) {
            refreshDelayTimer.activeSeq = root._loadSeq;
            refreshDelayTimer.restart();
            return;
        }

        var shouldClose = root.closeOnExec
            || ((root._waitSockets.length > 0 || root.printSelection) && root.customExecCmd === "")
            || (keyNum > 0 && cmdStr === "" && (root._waitSockets.length > 0 || root.printSelection));
        if (shouldClose) {
            root._flushWaitSocketsPayload(statusStr, payloadStr, exitCode);
            root.closeLauncher();
        }
    }

    function _executeTextSubmission(typedText, targetCmd, keyNum, isNoMatch) {
        if (root.historyFile !== "" && root.customFormat === "f" && !root.passwordMode && typedText !== "") {
            root._appendHistory(typedText);
        }
        var retv = keyNum > 0 ? String(9 + keyNum) : "2";
        if (isNoMatch) {
            var formattedTxt = applyFormat(typedText);
            _dispatchSelectionExecution(formattedTxt, targetCmd, keyNum, retv, "", false, false);
        } else {
            _dispatchSelectionExecution(typedText, targetCmd, keyNum, retv, "", true, false);
        }
    }

    function launchSelected(execCmdOverride, customKeyNum) {
        if (!root._sessionOpen || !root._ownsShell) return;
        var keyNum = (customKeyNum !== undefined && customKeyNum !== null) ? Number(customKeyNum) : 0;
        var resolved = (execCmdOverride !== undefined && execCmdOverride !== null && String(execCmdOverride) !== "")
                       ? String(execCmdOverride)
                       : null;
        var fallbackCmd = (keyNum > 0 && !root.rofiScriptMode) ? "" : customExecCmd;

        if (customFormat === "f") {
            var typed = shell.searchInput.text;
            var targetCmd = resolved !== null ? resolved : fallbackCmd;
            if (root.validateCmd !== "") {
                _startValidation(typed, targetCmd, keyNum, false);
                return;
            }
            _executeTextSubmission(typed, targetCmd, keyNum, false);
            return;
        }

        if (multiSelect && selectedEntries.length > 0) {
            var parts = [];
            var firstInfo = "";
            for (var i = 0; i < selectedEntries.length; i++) {
                var ent = selectedEntries[i];
                if (i === 0 && ent.info) firstInfo = ent.info;
                parts.push(_formatItemOutput(ent.value, ent.origIndex));
            }
            var joined = parts.join(outputSep);
            var realCmd = resolved !== null ? resolved : fallbackCmd;
            var retvM = keyNum > 0 ? String(9 + keyNum) : "1";
            _dispatchSelectionExecution(joined, realCmd, keyNum, retvM, firstInfo, false, true);
            return;
        }

        if (filteredItems.length === 0) {
            if (!noMatchExec) return;
            var typedTxt = shell.searchInput.text;
            if (typedTxt === "") return;
            var realCmd2 = resolved !== null ? resolved : fallbackCmd;
            if (root.validateCmd !== "") {
                _startValidation(typedTxt, realCmd2, keyNum, true);
                return;
            }
            _executeTextSubmission(typedTxt, realCmd2, keyNum, true);
            return;
        }

        var idx = Math.max(0, Math.min(selectedIndex < 0 ? 0 : selectedIndex, filteredItems.length - 1));
        var selItem = filteredItems[idx];
        if (!selItem || selItem.nonselectable === true) return;
        var origIdx = (selItem.origIndex !== undefined && selItem.origIndex !== null) ? selItem.origIndex : idx;
        var toSend = _formatItemOutput(selItem.value, origIdx);

        var realCmd3 = resolved !== null ? resolved : fallbackCmd;
        var retv3 = keyNum > 0 ? String(9 + keyNum) : "1";
        _dispatchSelectionExecution(toSend, realCmd3, keyNum, retv3, selItem.info || "", false, false);
    }

    function closeLauncher() {
        if (!shell || shell.isClosing || !shell.active || !root._ownsShell) return;
        shell.closeShell();
    }

    function forceHideImmediate() {
        if (shell && root._ownsShell) shell.forceHideImmediate();
    }

    function _stopAllWork() {
        root._validateSeq++;
        holdBodyHeightTimer.stop();
        fadeOutTimer.stop();
        fadeOutTimer.pendingData = null;
        filterDebounce.stop();
        previewDebounce.stop();
        previewTimeoutTimer.stop();
        validateTimeoutTimer.stop();
        refreshDelayTimer.stop();
        pollTimer.stop();
        if (listProc.running) listProc.running = false;
        if (searchProc.running) searchProc.running = false;
        if (stdinProc.running) stdinProc.running = false;
        if (bgListProc.running) bgListProc.running = false;
        if (previewProc.running) previewProc.running = false;
        if (validateProc.running) validateProc.running = false;
        if (rofiScriptProc.running) rofiScriptProc.running = false;
        if (root._deleteTempStdinAfterRead && root._pendingTempStdinFile !== "") {
            Quickshell.execDetached(["rm", "-f", "--", root._pendingTempStdinFile]);
        }
        root._pendingTempStdinFile = "";
        root._deleteTempStdinAfterRead = false;
    }

    function _doClose() {
        root._sessionOpen = false;
        root._loadSeq++;
        root._previewSeq++;
        root._holdingBodyHeight = false;
        root._fadingOut = false;
        bodyFadeAnim.enabled = false;
        root._bodyOpacity = 1.0;
        bodyFadeAnim.enabled = Qt.binding(() => Theme.animationsEnabled && !GamemodeService.gamemodeActive);
        isFadingOut = false;
        _stopAllWork();
        _clearPreviewContent();
        root._currentItemHasStaticPreview = false;
        root._previewTitle = "";
        root._previewSubtitle = "";
        root._showingValidationError = false;
        root._savedMesgText = "";
        root._historyItems = [];
        root._historyIndex = -1;
        root._historyDraft = "";
        root._activeSearchQuery = "";
        prevItems = [];
        prevPlaceholder = "";
        prevIcon = "";
        prevMesgText = "";
        prevLayoutMode = "list";
        prevGridColumns = 3;
        prevGridCellHeight = 148;
        prevCustomMarkup = false;
        prevHighlightRadius = 10;
        prevListContentY = 0;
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
        selectedEntries = [];
        selectedIndex = 0;
        _resetMouseNav();
        resultsHeight = 0;
        listLoadComplete = false;
        if (shell && root._ownsShell) {
            shell.inputError = false;
            shell.resetSearchInput();
        }
        if (!root._resultSent) {
            _flushWaitSocketsPayload("cancelled", "", 1);
        }
        root.closedDone();
    }

    function rowHeightForItem(item) {
        if (!item) return 44;
        if (item.isImage === true) return 132;
        if (item.subtitle && item.subtitle !== "") return 54;
        return 44;
    }

    readonly property bool showEmptyState: root.listLoadComplete
        && root.filteredItems.length === 0
        && root.customFormat !== "f"
        && !root.isFadingOut
        && !listProc.running
        && !searchProc.running
        && !stdinProc.running

    function calculateResultsHeight() {
        var items = filteredItems;
        if (items.length === 0) {
            return root.showEmptyState ? 64 : 0;
        }
        if (root.isGridLayout) {
            var totalRows = Math.ceil(items.length / Math.max(1, root.gridColumns));
            var maxRows = root._customLinesExplicit ? root.customLines : 4;
            var visRows = Math.min(totalRows, Math.max(1, maxRows));
            return visRows * root.gridCellHeight + 16;
        }
        var n = Math.min(items.length, customLines);
        var h = 0;
        for (var i = 0; i < n; i++) {
            h += rowHeightForItem(items[i]);
        }
        return h + 16;
    }

    onFilteredItemsChanged: {
        if (listLoadComplete && !isFadingOut) {
            resultsHeight = calculateResultsHeight();
        }
        if (root._sessionOpen && root._ownsShell) {
            root._updatePreviewForCurrentItem();
        }
    }

    onListLoadCompleteChanged: {
        if (listLoadComplete && !isFadingOut) {
            resultsHeight = calculateResultsHeight();
        }
    }

    onShowEmptyStateChanged: {
        if (listLoadComplete && !isFadingOut) {
            resultsHeight = calculateResultsHeight();
        }
    }

    onLayoutModeChanged: {
        if (listLoadComplete && !isFadingOut) {
            resultsHeight = calculateResultsHeight();
        }
    }

    onGridColumnsChanged: {
        if (listLoadComplete && !isFadingOut) {
            resultsHeight = calculateResultsHeight();
        }
    }

    onGridCellHeightChanged: {
        if (listLoadComplete && !isFadingOut) {
            resultsHeight = calculateResultsHeight();
        }
    }

    function _resetAllConfigDefaults() {
        customCwd = "";
        placeholder = I18n.t("launcher.custom.placeholder", "Selecciona una opción...");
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
        _iconsColorizeMode = -1;
        customMarkup = false;
        ignoreAccents = true;
        closeOnExec = true;
        customLines = 8;
        _customLinesExplicit = false;
        itemSep = "\n";
        debounceMs = 0;
        matchMode = "substring";
        customWidth = 560;
        customAnchor = "center";
        marginTop = 80;
        marginBottom = 80;
        keyCustom = ({});
        keyCustomRefresh = ({});

        printSelection = false;
        _resultSent = false;
        _exitCode = 0;
        lastOutput = "";
        _activeSearchQuery = "";

        previewCmd = "";
        previewPos = "right";
        previewWidth = 320;
        previewHeight = 240;
        previewDebounceMs = 120;
        previewMode = "auto";
        _clearPreviewContent();
        _currentItemHasStaticPreview = false;
        _previewTitle = "";
        _previewSubtitle = "";

        layoutMode = "list";
        gridColumns = 3;
        gridCellHeight = 148;
        _suppressScrollReset = false;

        jsonRows = false;
        rofiScriptMode = false;
        rofiData = "";
        _headerActiveIndices = ({});
        _headerUrgentIndices = ({});
        _rofiKeepSelection = false;
        _pendingSelectedRow = -1;

        backCmd = "";
        backOnEmptyBackspace = false;
        _justClearedByEditAt = 0;
        refreshOnKey = false;
        pollMs = 0;
        validateCmd = "";
        _savedMesgText = "";
        _showingValidationError = false;
        historyFile = "";
        _historyItems = [];
        _historyIndex = -1;
        _historyDraft = "";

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
            var osep = String(data.CUSTOM_OUTPUT_SEP);
            if (osep === "\\0" || osep.toUpperCase() === "NUL") outputSep = "\0";
            else if (osep === "\\n") outputSep = "\n";
            else if (osep === "\\t") outputSep = "\t";
            else outputSep = osep;
        }

        var rawFormat = (data.CUSTOM_FORMAT !== undefined ? String(data.CUSTOM_FORMAT) : "s").trim();
        if (/^f([1-9]\d*)?$/.test(rawFormat)) {
            customFormat = "f";
            selectedIndex = -1;
            var numStr = rawFormat.substring(1);
            var num = numStr === "" ? 1 : parseInt(numStr, 10);
            argPosition = (isNaN(num) || num < 1) ? 1 : Math.min(64, num);
        } else if (/^[sidqe]$/.test(rawFormat)) {
            customFormat = rawFormat;
            argPosition = 1;
        } else {
            customFormat = "s";
            argPosition = 1;
        }

        passwordMode = envBool(data.CUSTOM_PASSWORD);
        noMatchExec = envBool(data.CUSTOM_NO_MATCH_EXEC);
        autoSelect = envBool(data.CUSTOM_AUTO_SELECT);
        tokenize = envBool(data.CUSTOM_TOKENIZE);
        multiSelect = envBool(data.CUSTOM_MULTI_SELECT);
        iconsInRows = envBool(data.CUSTOM_ICONS_IN_ROWS);
        imagesInRows = envBool(data.CUSTOM_IMAGES_IN_ROWS);
        if (data.CUSTOM_ICONS_COLORIZE !== undefined && data.CUSTOM_ICONS_COLORIZE !== null) {
            var icRaw = String(data.CUSTOM_ICONS_COLORIZE).trim().toLowerCase();
            if (icRaw === "" || icRaw === "auto" || icRaw === "-1") {
                _iconsColorizeMode = -1;
                iconsColorize = false;
            } else {
                var icBool = envBool(icRaw);
                _iconsColorizeMode = icBool ? 1 : 0;
                iconsColorize = icBool;
            }
        }
        customMarkup = envBool(data.CUSTOM_MARKUP);
        ignoreAccents = (data.CUSTOM_IGNORE_ACCENTS !== undefined && String(data.CUSTOM_IGNORE_ACCENTS) !== "")
            ? envBool(data.CUSTOM_IGNORE_ACCENTS)
            : true;
        closeOnExec = (data.CUSTOM_CLOSE_ON_EXEC !== undefined && String(data.CUSTOM_CLOSE_ON_EXEC) !== "")
            ? envBool(data.CUSTOM_CLOSE_ON_EXEC)
            : true;
        printSelection = envBool(data._print) || envBool(data.CUSTOM_PRINT);

        if (data.CUSTOM_LINES !== undefined && String(data.CUSTOM_LINES).trim() !== "") {
            var n = parseInt(String(data.CUSTOM_LINES).trim(), 10);
            if (!isNaN(n) && n >= 1) {
                customLines = n;
                _customLinesExplicit = true;
            }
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

        // Preview config (3.b)
        if (data.CUSTOM_PREVIEW_CMD !== undefined && data.CUSTOM_PREVIEW_CMD !== null) {
            previewCmd = String(data.CUSTOM_PREVIEW_CMD);
        }
        if (data.CUSTOM_PREVIEW_POS !== undefined) {
            var pp = String(data.CUSTOM_PREVIEW_POS).trim().toLowerCase();
            if (pp === "right" || pp === "left" || pp === "top" || pp === "bottom") previewPos = pp;
        }
        if (data.CUSTOM_PREVIEW_WIDTH !== undefined) {
            var pw = parseInt(String(data.CUSTOM_PREVIEW_WIDTH).trim(), 10);
            if (!isNaN(pw)) previewWidth = Math.max(120, Math.min(900, pw));
        }
        if (data.CUSTOM_PREVIEW_HEIGHT !== undefined) {
            var ph = parseInt(String(data.CUSTOM_PREVIEW_HEIGHT).trim(), 10);
            if (!isNaN(ph)) previewHeight = Math.max(80, Math.min(800, ph));
        }
        if (data.CUSTOM_PREVIEW_DEBOUNCE_MS !== undefined) {
            var pd = parseInt(String(data.CUSTOM_PREVIEW_DEBOUNCE_MS).trim(), 10);
            if (!isNaN(pd) && pd >= 0) previewDebounceMs = pd;
        }
        if (data.CUSTOM_PREVIEW_MODE !== undefined) {
            var pMode = String(data.CUSTOM_PREVIEW_MODE).trim().toLowerCase();
            if (pMode === "auto" || pMode === "text" || pMode === "richtext" || pMode === "image") previewMode = pMode;
        }

        // Layout config (3.c)
        if (data.CUSTOM_LAYOUT !== undefined) {
            var lay = String(data.CUSTOM_LAYOUT).trim().toLowerCase();
            if (lay === "list" || lay === "grid") layoutMode = lay;
        }
        if (data.CUSTOM_COLUMNS !== undefined) {
            var cols = parseInt(String(data.CUSTOM_COLUMNS).trim(), 10);
            if (!isNaN(cols)) gridColumns = Math.max(2, Math.min(8, cols));
        }
        if (data.CUSTOM_CELL_HEIGHT !== undefined) {
            var ch = parseInt(String(data.CUSTOM_CELL_HEIGHT).trim(), 10);
            if (!isNaN(ch)) gridCellHeight = Math.max(72, Math.min(320, ch));
        }

        // JSON / Rofi / Chained menu / Validation / History (3.d & 3.e)
        jsonRows = envBool(data.CUSTOM_JSON_ROWS);
        rofiScriptMode = envBool(data.CUSTOM_ROFI_SCRIPT);
        if (data.CUSTOM_BACK_CMD !== undefined && data.CUSTOM_BACK_CMD !== null) {
            backCmd = String(data.CUSTOM_BACK_CMD);
        }
        backOnEmptyBackspace = envBool(data.CUSTOM_BACK_ON_EMPTY_BACKSPACE);
        refreshOnKey = envBool(data.CUSTOM_REFRESH_ON_KEY);
        if (data.CUSTOM_POLL_MS !== undefined && String(data.CUSTOM_POLL_MS).trim() !== "") {
            var pm = parseInt(String(data.CUSTOM_POLL_MS).trim(), 10);
            pollMs = (!isNaN(pm) && pm > 0) ? Math.max(500, pm) : 0;
        }
        if (data.CUSTOM_VALIDATE_CMD !== undefined && data.CUSTOM_VALIDATE_CMD !== null) {
            validateCmd = String(data.CUSTOM_VALIDATE_CMD);
        }
        if (data.CUSTOM_HISTORY_FILE !== undefined && data.CUSTOM_HISTORY_FILE !== null) {
            var hf = String(data.CUSTOM_HISTORY_FILE).trim();
            if (hf.indexOf("~/") === 0) {
                var hDir = Quickshell.env("HOME") || "";
                if (hDir !== "") hf = hDir + hf.substring(1);
            }
            historyFile = hf;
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
        var keyRefresh = {};
        for (var i = 1; i <= 9; i++) {
            var val = data["CUSTOM_KEY_CUSTOM_" + i];
            if (val && val !== "") {
                keys[i] = String(val);
            }
            if (envBool(data["CUSTOM_KEY_CUSTOM_" + i + "_REFRESH"])) {
                keyRefresh[i] = true;
            }
        }
        keyCustom = keys;
        keyCustomRefresh = keyRefresh;

        if (initialQuery !== "") {
            shell.searchInput.text = initialQuery;
            shell.searchInput.cursorPosition = initialQuery.length;
            root._activeSearchQuery = initialQuery;
            filterDebounce.stop();
        }

        if (historyFile !== "" && customFormat === "f" && !passwordMode) {
            Qt.callLater(function() {
                if (root._sessionOpen && !root._destroyed && historyFileView.path !== "") {
                    historyFileView.reload();
                }
            });
        }

        var stdinData = (data._stdinData !== undefined && data._stdinData !== null) ? String(data._stdinData) : "";
        var internalStdinFile = (data._stdinFile !== undefined && data._stdinFile !== null) ? String(data._stdinFile) : "";
        var userStdinFile = (data.CUSTOM_STDIN_FILE !== undefined && data.CUSTOM_STDIN_FILE !== null) ? String(data.CUSTOM_STDIN_FILE) : "";
        var stdinFile = internalStdinFile !== "" ? internalStdinFile : userStdinFile;
        var shouldDeleteStdin = internalStdinFile !== "";

        root._loadSeq++;
        var seq = root._loadSeq;
        if (execSearchCmd !== "") {
            listProc.running = false;
            stdinProc.running = false;
            Qt.callLater(function() {
                if (root._sessionOpen && !root._destroyed && root._loadSeq === seq) {
                    root.filterItems(shell.searchInput.text);
                }
            });
        } else if (customListCmd !== "") {
            listProc.running = false;
            stdinProc.running = false;
            listProc.activeSeq = seq;
            listProc.command = _buildListCommand(customListCmd);
            Qt.callLater(function() {
                if (root._sessionOpen && !root._destroyed && root._loadSeq === seq) {
                    listProc.running = true;
                }
            });
        } else if (stdinData !== "") {
            listProc.running = false;
            stdinProc.running = false;
            root._suppressReparse = true;
            var sLines = stdinData.split(root.itemSep);
            for (var si = 0; si < sLines.length && allItems.length < root._maxCustomItems; si++) {
                root.pushItem(sLines[si]);
            }
            root._suppressReparse = false;
            root._finalizeLoadedItems(seq);
        } else if (stdinFile !== "") {
            listProc.running = false;
            stdinProc.running = false;
            stdinProc.activeSeq = seq;
            root._pendingTempStdinFile = stdinFile;
            root._deleteTempStdinAfterRead = shouldDeleteStdin;
            stdinProc.command = [
                "/bin/sh", "-c",
                shouldDeleteStdin ? "cat -- \"$0\" 2>/dev/null; rm -f -- \"$0\"" : "cat -- \"$0\" 2>/dev/null",
                stdinFile
            ];
            Qt.callLater(function() {
                if (root._sessionOpen && !root._destroyed && root._loadSeq === seq) {
                    stdinProc.running = true;
                }
            });
        } else {
            listProc.running = false;
            stdinProc.running = false;
            allItems = [];
            filteredItems = [];
            _rawLines = [];
            resultsHeight = 0;
            root._holdingBodyHeight = false;
            holdBodyHeightTimer.stop();
            listLoadComplete = true;
            activeOpacity = 1.0;
            resultsHeight = calculateResultsHeight();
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
            || (payloadObj.CUSTOM_LIST_CMD !== undefined && String(payloadObj.CUSTOM_LIST_CMD) !== "")
            || (payloadObj._stdinFile !== undefined && String(payloadObj._stdinFile) !== "");

        if (root.sharedShell && !OverlayManager.canOpen("launcher")) {
            root._flushWaitSocketsPayload("cancelled", "", 1);
            return;
        }

        root.aboutToOpen();
        var accepted = shell.requestOpen(root.ownerId, function(prevBodyH, prevExp) {
            root._sessionOpen = true;
            root._loadSeq++;
            root._previewSeq++;
            root._fadingOut = false;
            isFadingOut = false;
            root._stopAllWork();
            root._clearPreviewContent();
            root._currentItemHasStaticPreview = false;

            prevItems = [];
            prevPlaceholder = "";
            prevIcon = "";
            prevMesgText = "";
            prevLayoutMode = "list";
            prevGridColumns = 3;
            prevGridCellHeight = 148;
            prevCustomMarkup = false;
            prevHighlightRadius = 10;
            prevListContentY = 0;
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
            selectedEntries = [];
            selectedIndex = 0;
            _resetMouseNav();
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
        if (accepted === false) {
            root._flushWaitSocketsPayload("cancelled", "", 1);
        }
    }

    function refreshFromData(data) {
        if (!shell) return;
        var focused = shell.resolveFocusedScreen();
        if (shell.isDifferentMonitor(focused)) {
            shell.migrateToMonitor(focused);
        }

        shell.restartScrollbarCooldown();

        if (!isFadingOut) {
            var prevView = _activeView();
            prevItems = filteredItems;
            prevPlaceholder = placeholder;
            prevIcon = customIcon;
            prevMesgText = mesgText;
            prevLayoutMode = layoutMode;
            prevGridColumns = gridColumns;
            prevGridCellHeight = gridCellHeight;
            prevCustomMarkup = customMarkup;
            prevHighlightRadius = effectiveHighlightRadius;
            prevListContentY = (prevView && prevView.contentY !== undefined) ? prevView.contentY : 0;

            prevAnim.enabled = false;
            prevOpacity = 1.0;
            prevAnim.enabled = Qt.binding(() => Theme.animationsEnabled && !GamemodeService.gamemodeActive);

            activeAnim.enabled = false;
            activeOpacity = 0.0;
            activeAnim.enabled = Qt.binding(() => Theme.animationsEnabled && !GamemodeService.gamemodeActive);

            prevOpacity = 0.0;

            if (root._ownsShell) {
                shell.prevIconSource = root.resolveRowIconSource(customIcon);
                shell.prevPlaceholderText = placeholder;
                shell.setSearchOpacityImmediate(0.0, 1.0);
                shell.prevOpacity = 0.0;
            }
        }

        root._loadSeq++;
        root._previewSeq++;
        isFadingOut = true;
        if (listProc.running) listProc.running = false;
        if (searchProc.running) searchProc.running = false;
        if (stdinProc.running) stdinProc.running = false;
        if (bgListProc.running) bgListProc.running = false;
        if (previewProc.running) previewProc.running = false;
        if (validateProc.running) validateProc.running = false;
        if (rofiScriptProc.running) rofiScriptProc.running = false;
        filterDebounce.stop();
        previewDebounce.stop();
        refreshDelayTimer.stop();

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
            root.prevLayoutMode = "list";
            root.prevListContentY = 0;

            root.allItems = [];
            root.filteredItems = [];
            root._rawLines = [];
            root.selectedValues = [];
            root.selectedEntries = [];
            root.selectedIndex = 0;
            root._resetMouseNav();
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
                    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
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
                    if (act === "reload") {
                        root.reloadList(true);
                        root._replyAndClose(clientSock, "OK");
                        return;
                    }

                    var payload = (parsed.data && typeof parsed.data === "object" && !Array.isArray(parsed.data)) ? parsed.data : parsed;
                    if (!root._resultSent && root._waitSockets.length > 0) {
                        root._flushWaitSocketsPayload("cancelled", "", 1);
                    }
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
                    var parsed = JSON.parse(jsonData);
                    if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) data = parsed;
                } catch (e) {
                    console.warn("[CustomLauncher] Invalid JSON in open():", e);
                }
            }
            if (!root._resultSent && root._waitSockets.length > 0) {
                root._flushWaitSocketsPayload("cancelled", "", 1);
            }
            root.openFromData(data);
        }

        function refresh(jsonData: string) {
            var data = {};
            if (jsonData && jsonData.trim() !== "") {
                try {
                    var parsed = JSON.parse(jsonData);
                    if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) data = parsed;
                } catch (e) {
                    console.warn("[CustomLauncher] Invalid JSON in refresh():", e);
                }
            }
            if (!root._resultSent && root._waitSockets.length > 0) {
                root._flushWaitSocketsPayload("cancelled", "", 1);
            }
            root.openFromData(data);
        }

        function close() {
            root.closeLauncher();
        }

        function closeImmediate() {
            root.forceHideImmediate();
        }

        function reloadList() {
            root.reloadList(true);
        }

        function isActive(): bool {
            return root.active && !shell.isClosing;
        }
    }

    // ── Bindings y conexión hacia el cascarón compartido ─────────────────────
    readonly property string _multiCountText: (root.multiSelect && root.selectedEntries.length > 0)
        ? I18n.t("launcher.common.selected_count", "%1 marcados").replace("%1", root.selectedEntries.length)
        : ""
    readonly property string _effectiveMesgText: (root.mesgText !== "" && root._multiCountText !== "")
        ? (root.mesgText + "  ·  " + root._multiCountText)
        : (root.mesgText !== "" ? root.mesgText : root._multiCountText)
    readonly property int _mesgH: root._effectiveMesgText !== "" ? 22 : 0

    Binding { target: root.shell; property: "pillWidth"; value: root.customWidth; when: root._ownsShell }
    Binding { target: root.shell; property: "pillHeight"; value: 52; when: root._ownsShell }
    Binding { target: root.shell; property: "pillAnchor"; value: root.customAnchor; when: root._ownsShell }
    Binding { target: root.shell; property: "marginTop"; value: root.marginTop; when: root._ownsShell }
    Binding { target: root.shell; property: "marginBottom"; value: root.marginBottom; when: root._ownsShell }
    Binding { target: root.shell; property: "bodyHeight"; value: root._holdingBodyHeight ? root._heldBodyHeight : (root._mesgH + root.resultsHeight); when: root._ownsShell }
    Binding { target: root.shell; property: "expanded"; value: root._holdingBodyHeight ? root._heldExpanded : (root.resultsHeight > 0 || root._mesgH > 0); when: root._ownsShell }
    Binding { target: root.shell; property: "bgOpacity"; value: root.effectiveBgOpacity; when: root._ownsShell }
    Binding { target: root.shell; property: "compactRadius"; value: root.effectiveCompactRadius; when: root._ownsShell }
    Binding { target: root.shell; property: "expandedRadius"; value: root.effectiveExpandedRadius; when: root._ownsShell }
    Binding { target: root.shell; property: "adaptiveHighlightContrast"; value: root.adaptiveHighlightContrast; when: root._ownsShell }
    Binding { target: root.shell; property: "highContrastHighlight"; value: root.highContrastHighlight; when: root._ownsShell }
    Binding { target: root.shell; property: "backdropTriggerKey"; value: (root.shell ? root.shell.searchInput.text : "") + "|" + Math.round(root.shell ? root.shell.cardHeight : 0); when: root._ownsShell }
    Binding { target: root.shell; property: "iconSource"; value: root.resolveRowIconSource(root.customIcon); when: root._ownsShell }
    Binding { target: root.shell; property: "iconColor"; value: Theme.text; when: root._ownsShell }
    Binding { target: root.shell; property: "iconOpacity"; value: 0.5; when: root._ownsShell }
    Binding { target: root.shell; property: "iconMipmap"; value: true; when: root._ownsShell }
    Binding { target: root.shell; property: "placeholderText"; value: root.placeholder; when: root._ownsShell }
    Binding { target: root.shell; property: "showPlaceholder"; value: root.shell ? root.shell.searchInput.text.length === 0 : true; when: root._ownsShell }
    Binding { target: root.shell; property: "passwordMode"; value: root.passwordMode; when: root._ownsShell }
    Binding { target: root.shell; property: "loading"; value: (listProc.running || searchProc.running || stdinProc.running) && !root.listLoadComplete; when: root._ownsShell }
    Binding { target: root.shell; property: "showBackButton"; value: root.backCmd !== ""; when: root._ownsShell }
    Binding {
        target: root.shell
        property: "sendActive"
        value: root.customFormat === "f"
            || root.filteredItems.length > 0
            || (root.noMatchExec && root.shell && root.shell.searchInput.text !== "")
            || (root.multiSelect && root.selectedValues.length > 0)
        when: root._ownsShell
    }
    Binding { target: root.shell; property: "resultsListItem"; value: root.isGridLayout ? gridViewLoader.item : resultsList; when: root._ownsShell }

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
            root._activeSearchQuery = text;
            root._validateSeq++;
            if (validateProc.running) validateProc.running = false;
            validateTimeoutTimer.stop();
            if (root.shell && root.shell.inputError) root.shell.inputError = false;
            if (text === "") {
                root._justClearedByEditAt = Date.now();
            }
            if (root._showingValidationError) {
                root.mesgText = root._savedMesgText;
                root._showingValidationError = false;
            }
            if (!root._suppressHistoryReset) {
                root._historyIndex = -1;
            }
            if (root.debounceMs <= 0) root.filterItems(text);
            else { filterDebounce.interval = root.debounceMs; filterDebounce.restart(); }
        }

        function onReturnPressed() { root.launchSelected(); }

        function onUpPressed() {
            if (root.customFormat === "f" && !root.passwordMode && root.historyFile !== "" && root._historyItems.length > 0) {
                root._navigateHistory(-1);
                return;
            }
            root._registerNavKey();
            if (root.filteredItems.length > 0) {
                root._moveSelectionBy(root.isGridLayout ? -root.gridColumns : -1);
            }
        }

        function onDownPressed() {
            if (root.customFormat === "f" && !root.passwordMode && root.historyFile !== "" && root._historyItems.length > 0) {
                root._navigateHistory(1);
                return;
            }
            root._registerNavKey();
            if (root.filteredItems.length > 0) {
                root._moveSelectionBy(root.isGridLayout ? root.gridColumns : 1);
            }
        }

        function onLeftPressed(event) {
            if (root.isGridLayout && root.filteredItems.length > 0) {
                root._registerNavKey();
                root._moveSelectionBy(-1);
                event.accepted = true;
            }
        }

        function onRightPressed(event) {
            if (root.isGridLayout && root.filteredItems.length > 0) {
                root._registerNavKey();
                root._moveSelectionBy(1);
                event.accepted = true;
            }
        }

        function onPageUpPressed() {
            root._registerNavKey();
            root._moveSelectionPage(-1);
        }

        function onPageDownPressed() {
            root._registerNavKey();
            root._moveSelectionPage(1);
        }

        function onHomePressed() {
            root._registerNavKey();
            var first = root._firstSelectableIndex();
            if (first >= 0) root.selectedIndex = first;
        }

        function onEndPressed() {
            root._registerNavKey();
            var last = root._lastSelectableIndex();
            if (last >= 0) root.selectedIndex = last;
        }

        function onAltNumberPressed(slot) {
            if (!root.confEnableAltShortcuts) return;
            var v = root._activeView();
            var baseIdx = (v && typeof v.firstVisibleIndex === "function") ? v.firstVisibleIndex() : 0;
            var targetIdx = baseIdx + slot;
            if (targetIdx >= 0 && targetIdx < root.filteredItems.length && !root.filteredItems[targetIdx].nonselectable) {
                root.selectedIndex = targetIdx;
                root.launchSelected();
            }
        }

        function onBackPressed(fromEmptyBackspace) {
            if (root.backCmd === "") return;
            if (fromEmptyBackspace && !root.backOnEmptyBackspace) return;
            if (fromEmptyBackspace && !(root.shell && root.shell.altHeld) && (Date.now() - root._justClearedByEditAt) < 450) {
                return;
            }
            root._triggerBackCommand();
        }

        function onTabPressed(event) {
            if (root.multiSelect && root.filteredItems.length > 0) {
                var idx = root.selectedIndex < 0 ? 0 : root.selectedIndex;
                root.toggleSelectionAt(idx);
                event.accepted = true;
            }
        }

        function onKeyPressed(event) {
            if ((event.modifiers & Qt.ControlModifier)
                && event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
                var n = event.key - Qt.Key_0;
                if (root.keyCustom[n] || root.rofiScriptMode || root._waitSockets.length > 0 || root.printSelection) {
                    root.launchSelected(root.keyCustom[n] || "", n);
                    event.accepted = true;
                }
                return;
            }
            if (root.multiSelect && (((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_Space)
                || ((event.modifiers & Qt.AltModifier) && !(event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_A))) {
                root.toggleSelectAll();
                event.accepted = true;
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
            visible: root._effectiveMesgText !== ""
            anchors {
                top: parent.top
                left: parent.left; leftMargin: 20
                right: parent.right; rightMargin: 20
            }
            height: root._mesgH
            verticalAlignment: Text.AlignVCenter
            text: root._effectiveMesgText
            color: root._showingValidationError ? Theme.danger : Theme.muted
            Behavior on color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 150 }
            }
            font { pixelSize: 12; family: Theme.fontFamily }
            elide: Text.ElideRight
            textFormat: (root.customMarkup && !root._showingValidationError && root._multiCountText === "") ? Text.RichText : Text.PlainText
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
            textFormat: root.prevCustomMarkup ? Text.RichText : Text.PlainText
            opacity: root.prevOpacity
        }

        // ── Separador ────────────────────────────────────────────────────────
        Rectangle {
            id: separator
            visible: (root.filteredItems.length > 0 || root.showEmptyState) && root.showSeparator
            opacity: visible ? 1 : 0
            anchors {
                top: mesgLabel.visible ? mesgLabel.bottom : parent.top
                left: parent.left; leftMargin: 16
                right: parent.right; rightMargin: 16
            }
            height: 1
            color: Theme.tint(Theme.text, 0.10)
        }

        // ── Lista / Grilla de resultados previa (cross-fade) ─────────────────
        ClippingRectangle {
            id: prevResultsClipping
            visible: root.prevItems.length > 0
            radius: 0
            color: "transparent"
            opacity: root.prevOpacity
            enabled: false

            anchors {
                top: mesgLabel.visible ? mesgLabel.bottom : parent.top
                topMargin: 8
                left: parent.left; leftMargin: 8
                right: parent.right; rightMargin: 8
                bottom: parent.bottom
                bottomMargin: 8
            }

            ListView {
                id: prevResultsList
                visible: root.prevLayoutMode !== "grid"
                anchors.fill: parent
                clip: true
                model: root.prevLayoutMode !== "grid" ? root.prevItems : []
                interactive: false

                onModelChanged: {
                    if (root.prevListContentY > 0) {
                        contentY = root.prevListContentY;
                    }
                }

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
                    readonly property bool isSel: false
                    readonly property bool isActiveRow: modelData.active === true
                    readonly property bool isUrgentRow: modelData.urgent === true
                    readonly property bool isNonSelectable: modelData.nonselectable === true
                    readonly property bool hasSubtitle: !isImage && (modelData.subtitle || "") !== ""
                    readonly property bool hasBadge: !isImage && (modelData.badge || "") !== ""
                    readonly property bool isThemeSvg: (modelData.icon || "").indexOf("/") !== 0
                        && (modelData.icon || "").indexOf("file://") !== 0
                        && (modelData.icon || "").toLowerCase().endsWith(".svg")
                    readonly property bool shouldColorizeIcon: Boolean(modelData.iconColor)
                        || (root._iconsColorizeMode === 1)
                        || (root._iconsColorizeMode === -1 && isThemeSvg && (isUrgentRow || isActiveRow))
                    readonly property color iconTintColor: modelData.iconColor
                        ? modelData.iconColor
                        : (isUrgentRow ? Theme.danger : (isActiveRow ? Theme.accent : Theme.text))
                    readonly property color primaryTextColor: isUrgentRow
                        ? Theme.danger
                        : (isNonSelectable ? Theme.muted : (isActiveRow ? Theme.accent : Theme.text))

                    width: prevResultsList.width - prevResultsSb.reservedSpace
                    height: root.rowHeightForItem(modelData)
                    opacity: isNonSelectable ? 0.55 : 1.0
                    radius: root.prevHighlightRadius
                    color: {
                        if (isUrgentRow) return Theme.tint(Theme.danger, 0.14);
                        if (isActiveRow) return Theme.tint(Theme.accent, 0.10);
                        return "transparent";
                    }

                    Rectangle {
                        visible: isActiveRow && !isImage
                        x: 4
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3
                        height: 20
                        radius: Math.min(2, root.prevHighlightRadius)
                        color: Theme.accent
                    }

                    Row {
                        id: prevRightMetaRow
                        anchors {
                            right: parent.right
                            rightMargin: 12
                            verticalCenter: parent.verticalCenter
                        }
                        spacing: 8

                        Rectangle {
                            id: prevBadgePill
                            visible: hasBadge
                            anchors.verticalCenter: parent.verticalCenter
                            height: 20
                            width: prevBadgeLabel.implicitWidth + 12
                            radius: root.prevHighlightRadius === 0 ? 0 : Theme.radiusSm
                            color: modelData.badgeColor
                                ? Theme.tint(modelData.badgeColor, 0.16)
                                : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.09)
                            border.width: 1
                            border.color: modelData.badgeColor
                                ? Theme.tint(modelData.badgeColor, 0.35)
                                : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)

                            Text {
                                id: prevBadgeLabel
                                anchors.centerIn: parent
                                text: modelData.badge || ""
                                color: modelData.badgeColor ? modelData.badgeColor : Theme.muted
                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeCaption; bold: true }
                            }
                        }
                    }

                    Image {
                        id: rowIconPrev
                        visible: !isImage && (modelData.icon || "") !== ""
                        anchors {
                            left: parent.left; leftMargin: 16
                            verticalCenter: parent.verticalCenter
                        }
                        width: visible ? 18 : 0
                        height: 18
                        source: visible ? root.resolveRowIconSource(modelData.icon) : ""
                        sourceSize: Qt.size(18, 18)
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                        layer.enabled: root._windowVisible && rowIconPrev.visible && (root._iconsColorizeMode !== 0 || Boolean(modelData.iconColor))
                        layer.effect: MultiEffect {
                            colorization: shouldColorizeIcon ? 1.0 : 0.0
                            colorizationColor: iconTintColor
                        }
                    }

                    ClippingRectangle {
                        visible: isImage
                        anchors.centerIn: parent
                        width: 240
                        height: 112
                        radius: root.prevHighlightRadius > 0 ? Math.min(8, root.prevHighlightRadius) : 0
                        clip: true
                        color: Theme.tint(Theme.surface, 0.5)

                        Image {
                            anchors.fill: parent
                            source: isImage ? root.toImageUrl(modelData.imgPath) : ""
                            fillMode: Image.PreserveAspectCrop
                            sourceSize: Qt.size(240, 112)
                            asynchronous: true
                            cache: false
                        }
                    }

                    Text {
                        visible: !isImage && !hasSubtitle
                        anchors {
                            left: parent.left
                            leftMargin: rowIconPrev.visible ? 44 : 16
                            right: prevRightMetaRow.left
                            rightMargin: prevRightMetaRow.width > 0 ? 10 : 4
                            verticalCenter: parent.verticalCenter
                        }
                        text: modelData.display || ""
                        color: primaryTextColor
                        font {
                            pixelSize: 14
                            family: Theme.fontFamily
                            bold: isActiveRow
                        }
                        elide: Text.ElideRight
                        textFormat: root.prevCustomMarkup ? Text.RichText : Text.PlainText
                    }

                    Column {
                        visible: !isImage && hasSubtitle
                        anchors {
                            left: parent.left
                            leftMargin: rowIconPrev.visible ? 44 : 16
                            right: prevRightMetaRow.left
                            rightMargin: prevRightMetaRow.width > 0 ? 10 : 4
                            verticalCenter: parent.verticalCenter
                        }
                        spacing: 1

                        Text {
                            width: parent.width
                            text: modelData.display || ""
                            color: primaryTextColor
                            font {
                                pixelSize: 14
                                family: Theme.fontFamily
                                bold: isActiveRow
                            }
                            elide: Text.ElideRight
                            textFormat: root.prevCustomMarkup ? Text.RichText : Text.PlainText
                        }

                        Text {
                            width: parent.width
                            text: modelData.subtitle || ""
                            color: Theme.muted
                            font { pixelSize: 11; family: Theme.fontFamily }
                            elide: Text.ElideRight
                            textFormat: root.prevCustomMarkup ? Text.RichText : Text.PlainText
                        }
                    }
                }
            }

            Loader {
                id: prevGridLoader
                active: root.prevLayoutMode === "grid" && root.prevItems.length > 0
                visible: active
                anchors.fill: parent

                sourceComponent: Component {
                    GridView {
                        id: prevGridView
                        clip: true
                        interactive: false
                        model: root.prevItems
                        cellWidth: Math.max(48, Math.floor((width - prevGridSb.reservedSpace) / Math.max(1, root.prevGridColumns)))
                        cellHeight: root.prevGridCellHeight

                        onModelChanged: {
                            if (root.prevListContentY > 0) {
                                contentY = root.prevListContentY;
                            }
                        }

                        ScrollBar.vertical: CustomScrollBar {
                            id: prevGridSb
                            thickness: 3
                            gap: 3
                            thumbOpacity: 0.65
                            interactive: false
                            suppressed: !(shell && shell.scrollbarReady)
                        }

                        delegate: Item {
                            required property var modelData
                            required property int index

                            readonly property bool isImage: modelData.isImage === true
                            readonly property bool isActiveRow: modelData.active === true
                            readonly property bool isUrgentRow: modelData.urgent === true
                            readonly property bool isNonSelectable: modelData.nonselectable === true
                            readonly property bool hasIcon: !isImage && (modelData.icon || "") !== ""
                            readonly property bool hasSubtitle: (modelData.subtitle || "") !== ""
                            readonly property bool isThemeSvg: (modelData.icon || "").indexOf("/") !== 0
                                && (modelData.icon || "").indexOf("file://") !== 0
                                && (modelData.icon || "").toLowerCase().endsWith(".svg")
                            readonly property bool shouldColorizeIcon: Boolean(modelData.iconColor)
                                || (root._iconsColorizeMode === 1)
                                || (root._iconsColorizeMode === -1 && isThemeSvg && (isUrgentRow || isActiveRow))
                            readonly property color iconTintColor: modelData.iconColor
                                ? modelData.iconColor
                                : (isUrgentRow ? Theme.danger : (isActiveRow ? Theme.accent : Theme.text))
                            readonly property color primaryTextColor: isUrgentRow
                                ? Theme.danger
                                : (isNonSelectable ? Theme.muted : (isActiveRow ? Theme.accent : Theme.text))

                            width: prevGridView.cellWidth
                            height: prevGridView.cellHeight
                            opacity: isNonSelectable ? 0.55 : 1.0

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 3
                                radius: root.prevHighlightRadius
                                clip: true
                                color: isUrgentRow
                                    ? Theme.tint(Theme.danger, 0.14)
                                    : (isActiveRow
                                        ? Theme.tint(Theme.accent, 0.10)
                                        : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.03))

                                Item {
                                    id: prevCellVisual
                                    anchors {
                                        top: parent.top; topMargin: 8
                                        left: parent.left; leftMargin: 8
                                        right: parent.right; rightMargin: 8
                                        bottom: prevCellLabels.top; bottomMargin: 6
                                    }
                                    visible: isImage || hasIcon

                                    ClippingRectangle {
                                        visible: isImage
                                        anchors.fill: parent
                                        radius: root.prevHighlightRadius > 0 ? Math.max(4, root.prevHighlightRadius - 3) : 0
                                        clip: true
                                        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.5)

                                        Image {
                                            anchors.fill: parent
                                            source: isImage ? root.toImageUrl(modelData.imgPath) : ""
                                            fillMode: Image.PreserveAspectCrop
                                            sourceSize: Qt.size(Math.max(48, Math.round(prevCellVisual.width)), Math.max(48, Math.round(prevCellVisual.height)))
                                            smooth: true
                                            mipmap: false
                                            asynchronous: true
                                            cache: false
                                        }
                                    }

                                    Image {
                                        id: prevGridIcon
                                        visible: hasIcon
                                        anchors.centerIn: parent
                                        width: Math.min(40, Math.max(20, Math.round(prevCellVisual.height * 0.6)))
                                        height: width
                                        source: visible ? root.resolveRowIconSource(modelData.icon) : ""
                                        sourceSize: Qt.size(width, height)
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                        mipmap: true
                                        layer.enabled: root._windowVisible && prevGridIcon.visible && (root._iconsColorizeMode !== 0 || Boolean(modelData.iconColor))
                                        layer.effect: MultiEffect {
                                            colorization: shouldColorizeIcon ? 1.0 : 0.0
                                            colorizationColor: iconTintColor
                                        }
                                    }
                                }

                                Column {
                                    id: prevCellLabels
                                    anchors {
                                        left: parent.left; leftMargin: 8
                                        right: parent.right; rightMargin: 8
                                        bottom: (isImage || hasIcon) ? parent.bottom : undefined
                                        bottomMargin: (isImage || hasIcon) ? 8 : 0
                                        verticalCenter: (isImage || hasIcon) ? undefined : parent.verticalCenter
                                    }
                                    spacing: 1

                                    Text {
                                        width: parent.width
                                        text: modelData.display || ""
                                        color: primaryTextColor
                                        horizontalAlignment: Text.AlignHCenter
                                        elide: Text.ElideRight
                                        maximumLineCount: (isImage || hasIcon) ? 1 : 2
                                        wrapMode: (isImage || hasIcon) ? Text.NoWrap : Text.Wrap
                                        textFormat: root.prevCustomMarkup ? Text.RichText : Text.PlainText
                                        font {
                                            family: Theme.fontFamily
                                            pixelSize: Theme.fontSizeBody
                                            bold: isActiveRow
                                        }
                                    }

                                    Text {
                                        visible: hasSubtitle
                                        width: parent.width
                                        text: modelData.subtitle || ""
                                        color: Theme.muted
                                        horizontalAlignment: Text.AlignHCenter
                                        elide: Text.ElideRight
                                        textFormat: root.prevCustomMarkup ? Text.RichText : Text.PlainText
                                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeCaption }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ── Estado vacío ─────────────────────────────────────────────────────
        Item {
            id: emptyStateItem
            visible: root.showEmptyState
            opacity: root.activeOpacity
            anchors {
                top: mesgLabel.visible ? mesgLabel.bottom : parent.top
                left: parent.left; leftMargin: 16
                right: parent.right; rightMargin: 16
                bottom: parent.bottom
            }

            Text {
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width - 16)
                text: root._activeSearchQuery.trim() !== ""
                    ? I18n.t("launcher.common.no_results", "Sin resultados para «%1»").replace("%1", root._activeSearchQuery.trim())
                    : I18n.t("common.states.no_results", "Sin resultados")
                textFormat: Text.PlainText
                color: Theme.muted
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                font { pixelSize: Theme.fontSizeBody; family: Theme.fontFamily }
            }
        }

        // ── Lista / Grid de resultados ───────────────────────────────────────
        ClippingRectangle {
            id: resultsClipping
            visible: root.filteredItems.length > 0
            radius: 0
            color: "transparent"
            opacity: root.activeOpacity

            readonly property var activeView: root.isGridLayout ? gridViewLoader.item : resultsList
            readonly property real _gridAvailW: (gridViewLoader.item && gridViewLoader.item.width > 0)
                ? (gridViewLoader.item.width - gridViewLoader.item.reservedSpace)
                : Math.max(0, resultsClipping.width)
            readonly property real _gridCellW: Math.max(48, Math.floor(_gridAvailW / Math.max(1, root.gridColumns)))

            anchors {
                top: mesgLabel.visible ? mesgLabel.bottom : parent.top
                topMargin: 8
                left: parent.left; leftMargin: 8
                right: parent.right; rightMargin: 8
                bottom: parent.bottom
                bottomMargin: 8
            }

            LauncherHighlight {
                id: hlRect
                listView: resultsClipping.activeView
                gridMode: root.isGridLayout
                containerHeight: resultsClipping.height
                scrollbarReservedSpace: resultsClipping.activeView ? resultsClipping.activeView.reservedSpace : 0
                itemLeft: (root.isGridLayout && curIdx >= 0)
                    ? ((curIdx % Math.max(1, root.gridColumns)) * resultsClipping._gridCellW + 3)
                    : 0
                itemTop: root.isGridLayout
                    ? (curIdx >= 0
                        ? (Math.floor(curIdx / Math.max(1, root.gridColumns)) * root.gridCellHeight + 3)
                        : 0)
                    : (curIdx >= 0 ? resultsList.getItemTop(curIdx) : 0)
                itemWidth: root.isGridLayout
                    ? Math.max(0, resultsClipping._gridCellW - 6)
                    : -1
                itemHeight: root.isGridLayout
                    ? Math.max(0, root.gridCellHeight - 6)
                    : (curIdx >= 0 ? resultsList.getItemHeight(curIdx) : 44)
                defaultRowHeight: root.isGridLayout ? root.gridCellHeight : 44
                baseRadius: root.effectiveHighlightRadius
                expandedRadius: root.effectiveExpandedRadius
                showIndicator: root.showHighlightIndicator
                cardAnimating: Boolean(shell && shell.cardHeightAnimating)
                highContrastMode: root.effectiveHighContrast
            }

            LauncherResultsList {
                id: resultsList
                visible: !root.isGridLayout
                anchors.fill: parent
                clip: true

                model: root.isGridLayout ? [] : root.filteredItems
                targetIndex: root.selectedIndex
                suppressScrollReset: root._suppressScrollReset
                defaultRowHeight: 44
                scrollbarSuppressed: !(shell && shell.scrollbarReady)

                itemTopProvider: function(idx) {
                    var top = 0;
                    for (var i = 0; i < idx && i < root.filteredItems.length; i++) {
                        top += root.rowHeightForItem(root.filteredItems[i]);
                    }
                    return top;
                }
                itemHeightProvider: function(idx) {
                    if (idx >= 0 && idx < root.filteredItems.length) {
                        return root.rowHeightForItem(root.filteredItems[idx]);
                    }
                    return 44;
                }

                onItemHovered: function(idx) {
                    if (idx >= 0 && idx < root.filteredItems.length && !root.filteredItems[idx].nonselectable) {
                        root.selectedIndex = idx;
                    }
                }
                onWheelSelectIndex: function(idx, dir) {
                    if (idx >= 0 && idx < root.filteredItems.length) {
                        var d = (dir === -1) ? -1 : 1;
                        var resolved = root._findNearestSelectableIndex(idx, d);
                        if (resolved >= 0) root.selectedIndex = resolved;
                    }
                }

                delegate: Rectangle {
                    required property var modelData
                    required property int index

                    readonly property var rowItem: modelData || ({})
                    readonly property bool isSel: index === root.selectedIndex
                    readonly property bool isMarked: root.multiSelect && root.selectedValues.indexOf(rowItem.value) !== -1
                    readonly property bool isImage: rowItem.isImage === true
                    readonly property bool isActiveRow: rowItem.active === true
                    readonly property bool isUrgentRow: rowItem.urgent === true
                    readonly property bool isNonSelectable: rowItem.nonselectable === true
                    readonly property bool hasSubtitle: !isImage && (rowItem.subtitle || "") !== ""
                    readonly property bool hasBadge: !isImage && (rowItem.badge || "") !== ""
                    readonly property int quickSlot: (root.confEnableAltShortcuts && root.confShowAltBadges && root.shell && root.shell.altHeld) ? (index - resultsList.firstVisibleIndex()) : -1
                    readonly property bool showQuickSlot: Boolean(root.confEnableAltShortcuts && root.confShowAltBadges && root.shell && root.shell.altHeld && !isNonSelectable && quickSlot >= 0 && quickSlot <= 9)

                    readonly property color highlightColor: rowItem.iconColor
                        ? rowItem.iconColor
                        : (isUrgentRow ? Theme.danger : Theme.accent)
                    readonly property bool isThemeSvg: (rowItem.icon || "").indexOf("/") !== 0
                        && (rowItem.icon || "").indexOf("file://") !== 0
                        && (rowItem.icon || "").toLowerCase().endsWith(".svg")
                    readonly property bool shouldColorizeIcon: Boolean(rowItem.iconColor)
                        || (root._iconsColorizeMode === 1)
                        || (root._iconsColorizeMode === -1 && isThemeSvg && (isSel || isUrgentRow || isActiveRow))
                    readonly property color iconTintColor: rowItem.iconColor
                        ? ((isSel && root.effectiveHighContrast) ? Theme.readableOn(rowItem.iconColor, Theme.accent, 3.0) : rowItem.iconColor)
                        : (isSel ? root.selectionFgColor(Theme.accent)
                            : (isUrgentRow ? Theme.danger
                                : (isActiveRow ? Theme.accent : Theme.text)))
                    readonly property color primaryTextColor: isSel
                        ? root.selectionFgColor(Theme.accent)
                        : (isUrgentRow ? Theme.danger : (isNonSelectable ? Theme.muted : (isActiveRow ? Theme.accent : Theme.text)))
                    readonly property string qTrimmed: root._activeSearchQuery.trim()
                    readonly property bool useMatchHighlight: !root.customMarkup && qTrimmed !== ""
                    readonly property string highlightHex: String(isSel ? root.selectionFgColor(Theme.accent) : Theme.accent)
                    readonly property bool isLastItem: index === resultsList.count - 1

                    width: resultsList.width - resultsList.reservedSpace
                    height: root.rowHeightForItem(modelData)
                    opacity: isNonSelectable ? 0.55 : 1.0
                    topLeftRadius: root.effectiveHighlightRadius
                    topRightRadius: root.effectiveHighlightRadius
                    bottomLeftRadius: (isLastItem && root.effectiveHighlightRadius < root.effectiveExpandedRadius)
                        ? root.effectiveExpandedRadius
                        : root.effectiveHighlightRadius
                    bottomRightRadius: (isLastItem && root.effectiveHighlightRadius < root.effectiveExpandedRadius)
                        ? root.effectiveExpandedRadius
                        : root.effectiveHighlightRadius

                    color: {
                        if (!isSel && resultsList.mouseNavActive && rowHov.containsMouse && !isNonSelectable) {
                            return Theme.tint(Theme.text, 0.07);
                        }
                        if (!isSel && isUrgentRow) return Theme.tint(Theme.danger, 0.14);
                        if (!isSel && isActiveRow) return Theme.tint(Theme.accent, 0.10);
                        return "transparent";
                    }
                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 100 }
                    }

                    HoverHandler { id: rowHov }

                    Rectangle {
                        visible: isActiveRow && !isSel && !isImage
                        x: 4
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3
                        height: 20
                        radius: Math.min(2, root.effectiveHighlightRadius)
                        color: Theme.accent
                    }

                    Row {
                        id: rightMetaRow
                        anchors {
                            right: parent.right
                            rightMargin: 12
                            verticalCenter: parent.verticalCenter
                        }
                        spacing: 8

                        LauncherAltBadge {
                            active: showQuickSlot
                            slotOffset: quickSlot
                            isSelected: isSel
                            highContrast: root.effectiveHighContrast
                            badgeSize: 18
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Rectangle {
                            id: badgePill
                            visible: hasBadge
                            anchors.verticalCenter: parent.verticalCenter
                            height: 20
                            width: Math.min(badgeLabel.implicitWidth + 12, Math.max(40, Math.round(resultsList.width * 0.35)))
                            clip: true
                            radius: root.effectiveHighlightRadius === 0 ? 0 : Theme.radiusSm
                            color: rowItem.badgeColor
                                ? Theme.tint(rowItem.badgeColor, isSel ? 0.28 : 0.16)
                                : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, isSel ? 0.18 : 0.09)
                            border.width: 1
                            border.color: rowItem.badgeColor
                                ? Theme.tint(rowItem.badgeColor, 0.35)
                                : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)

                            Text {
                                id: badgeLabel
                                anchors.centerIn: parent
                                width: Math.min(implicitWidth, parent.width - 10)
                                text: rowItem.badge || ""
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                horizontalAlignment: Text.AlignHCenter
                                color: rowItem.badgeColor
                                    ? ((isSel && root.effectiveHighContrast) ? Theme.readableOn(rowItem.badgeColor, Theme.accent, 3.0) : rowItem.badgeColor)
                                    : (isSel ? root.selectionFgColor(Theme.accent) : Theme.muted)
                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeCaption; bold: true }
                            }
                        }

                        Rectangle {
                            visible: isMarked
                            anchors.verticalCenter: parent.verticalCenter
                            width: 8
                            height: 8
                            radius: 4
                            color: isSel ? root.selectionFgColor(Theme.accent) : Theme.accent
                        }
                    }

                    Image {
                        id: rowIcon
                        visible: !isImage && (rowItem.icon || "") !== ""
                        anchors {
                            left: parent.left; leftMargin: 16
                            verticalCenter: parent.verticalCenter
                        }
                        width: visible ? 18 : 0
                        height: 18
                        source: visible ? root.resolveRowIconSource(rowItem.icon) : ""
                        sourceSize: Qt.size(18, 18)
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                        layer.enabled: root._windowVisible && rowIcon.visible && (root._iconsColorizeMode !== 0 || Boolean(rowItem.iconColor))
                        layer.effect: MultiEffect {
                            colorization: shouldColorizeIcon ? 1.0 : 0.0
                            colorizationColor: iconTintColor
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
                        radius: root.effectiveHighlightRadius > 0 ? Math.min(8, root.effectiveHighlightRadius) : 0
                        clip: true
                        color:  Theme.tint(Theme.surface, 0.5)

                        Behavior on width {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            SpringAnimation {
                                spring: 10.0
                                damping: 0.65
                                mass: 1.00
                                epsilon: 0.50
                            }
                        }

                        Image {
                            id: thumbImg
                            anchors.fill: parent
                            source: isImage ? root.toImageUrl(rowItem.imgPath) : ""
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
                        visible: !isImage && !hasSubtitle
                        anchors {
                            left: parent.left
                            leftMargin: rowIcon.visible ? 44 : 16
                            right: rightMetaRow.left
                            rightMargin: rightMetaRow.width > 0 ? 10 : 4
                            verticalCenter: parent.verticalCenter
                        }
                        height: implicitHeight
                        text: useMatchHighlight
                            ? MatchUtils.highlightMatches(rowItem.display || "", root._activeSearchQuery, root.matchMode, root.tokenize, root.ignoreAccents, highlightHex)
                            : (rowItem.display || "")
                        color: primaryTextColor
                        pixelSize: 14
                        bold: isActiveRow && !isSel
                        textFormat: root.customMarkup ? Text.RichText : (useMatchHighlight ? Text.StyledText : Text.PlainText)
                        active: isSel && root._windowVisible
                        pauseDuration: 1500
                        msPerPx: 12
                        minDuration: 0
                        animateColor: true
                    }

                    Column {
                        visible: !isImage && hasSubtitle
                        anchors {
                            left: parent.left
                            leftMargin: rowIcon.visible ? 44 : 16
                            right: rightMetaRow.left
                            rightMargin: rightMetaRow.width > 0 ? 10 : 4
                            verticalCenter: parent.verticalCenter
                        }
                        spacing: 1

                        MenuMarqueeText {
                            width: parent.width
                            height: implicitHeight
                            text: useMatchHighlight
                                ? MatchUtils.highlightMatches(rowItem.display || "", root._activeSearchQuery, root.matchMode, root.tokenize, root.ignoreAccents, highlightHex)
                                : (rowItem.display || "")
                            color: primaryTextColor
                            pixelSize: 14
                            bold: isActiveRow && !isSel
                            textFormat: root.customMarkup ? Text.RichText : (useMatchHighlight ? Text.StyledText : Text.PlainText)
                            active: isSel && root._windowVisible
                            pauseDuration: 1500
                            msPerPx: 12
                            minDuration: 0
                            animateColor: true
                        }

                        Text {
                            width: parent.width
                            text: useMatchHighlight
                                ? MatchUtils.highlightMatches(rowItem.subtitle || "", root._activeSearchQuery, root.matchMode, root.tokenize, root.ignoreAccents, highlightHex)
                                : (rowItem.subtitle || "")
                            color: isSel ? Qt.rgba(primaryTextColor.r, primaryTextColor.g, primaryTextColor.b, 0.78) : Theme.muted
                            font { pixelSize: 11; family: Theme.fontFamily }
                            elide: Text.ElideRight
                            textFormat: root.customMarkup ? Text.RichText : (useMatchHighlight ? Text.StyledText : Text.PlainText)
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: isNonSelectable ? Qt.ArrowCursor : Qt.PointingHandCursor
                        hoverEnabled: !isNonSelectable
                        onEntered: {
                            if (!isNonSelectable) resultsList.handleItemEnter(index);
                        }
                        onExited: resultsList.handleItemExit(index)
                        onPositionChanged: (mouse) => {
                            if (!isNonSelectable) resultsList.handleItemHover(index, mouse, this);
                        }
                        onClicked: {
                            if (isNonSelectable) return;
                            root.selectedIndex = index;
                            root.launchSelected();
                        }
                    }
                }
            }

            // ── Vista en grilla / galería (lazy-loaded solo en layout grid) ──
            Loader {
                id: gridViewLoader
                active: root.isGridLayout
                visible: root.isGridLayout
                anchors.fill: parent

                sourceComponent: Component {
                    GridView {
                        id: gridView

                        property real targetContentY: 0
                        property int _prevIndex: 0
                        property bool _isWrapJump: false
                        property bool _modelResetting: false
                        property bool _rapidScrolling: false
                        property real _lastWheelTime: 0
                        property int _wheelBurstCount: 0
                        property real lastGlobalX: -1
                        property real lastGlobalY: -1
                        property bool mouseNavActive: false
                        property int hoveredIndex: -1
                        property int targetIndex: root.selectedIndex
                        readonly property real reservedSpace: gridSb.reservedSpace

                        onTargetIndexChanged: {
                            if (targetIndex >= 0 && currentIndex !== targetIndex) {
                                currentIndex = targetIndex;
                            }
                        }

                        clip: true
                        interactive: false
                        reuseItems: true
                        highlight: null
                        highlightFollowsCurrentItem: false
                        model: root.filteredItems
                        cellWidth: Math.max(48, Math.floor((width - reservedSpace) / Math.max(1, root.gridColumns)))
                        cellHeight: root.gridCellHeight

                        function resetMouseNav() {
                            gridView.mouseNavActive = false;
                            gridView.hoveredIndex = -1;
                            gridView.lastGlobalX = -1;
                            gridView.lastGlobalY = -1;
                        }

                        function handleItemEnter(idx) {
                            if (idx < 0 || idx >= gridView.count) return;
                            gridView.hoveredIndex = idx;
                            if (gridView.mouseNavActive && !root.filteredItems[idx].nonselectable) {
                                root.selectedIndex = idx;
                            }
                        }

                        function handleItemExit(idx) {
                            if (gridView.hoveredIndex === idx) {
                                gridView.hoveredIndex = -1;
                            }
                        }

                        function registerNavKey() {
                            gridView.mouseNavActive = false;
                            gridView.hoveredIndex = -1;
                            var now = Date.now();
                            var dt = now - gridView._lastWheelTime;
                            gridView._lastWheelTime = now;
                            if (dt < 90) {
                                gridView._wheelBurstCount++;
                                if (gridView._wheelBurstCount >= 3) {
                                    gridView._rapidScrolling = true;
                                    gridRapidTimer.restart();
                                }
                            } else {
                                gridView._wheelBurstCount = 0;
                            }
                        }

                        function handleItemHover(idx, mouse, mouseAreaItem) {
                            if (idx < 0 || idx >= gridView.count) return;
                            gridView.hoveredIndex = idx;
                            var pt = mouseAreaItem.mapToItem(null, mouse.x, mouse.y);
                            if (lastGlobalX < 0 || lastGlobalY < 0) {
                                lastGlobalX = pt.x;
                                lastGlobalY = pt.y;
                                return;
                            }
                            if (Math.abs(pt.x - lastGlobalX) > 2 || Math.abs(pt.y - lastGlobalY) > 2) {
                                lastGlobalX = pt.x;
                                lastGlobalY = pt.y;
                                mouseNavActive = true;
                                if (!root.filteredItems[idx].nonselectable) {
                                    root.selectedIndex = idx;
                                }
                            }
                        }

                        function firstVisibleIndex() {
                            if (gridView.count <= 0) return 0;
                            var row = Math.max(0, Math.floor((targetContentY + 2) / Math.max(1, cellHeight)));
                            return Math.min(gridView.count - 1, row * Math.max(1, root.gridColumns));
                        }

                        function getItemIndexAt(absX, absY) {
                            if (gridView.count <= 0) return -1;
                            var cols = Math.max(1, root.gridColumns);
                            var col = Math.max(0, Math.min(cols - 1, Math.floor(absX / Math.max(1, cellWidth))));
                            var row = Math.max(0, Math.floor(absY / Math.max(1, cellHeight)));
                            return Math.min(gridView.count - 1, row * cols + col);
                        }

                        function ensureIndexVisible(idx, immediate) {
                            if (count <= 0 || idx < 0) {
                                targetContentY = 0;
                                if (immediate) contentY = 0;
                                return;
                            }
                            var cols = Math.max(1, root.gridColumns);
                            var row = Math.floor(idx / cols);
                            var itemTop = row * cellHeight;
                            var itemBottom = itemTop + cellHeight;
                            var viewH = height;
                            var totalRows = Math.ceil(count / cols);
                            var totalContentH = totalRows * cellHeight;
                            var maxScroll = Math.max(0, totalContentH - viewH);

                            var newY = targetContentY;
                            if (itemBottom > targetContentY + viewH) {
                                newY = itemBottom - viewH;
                            } else if (itemTop < targetContentY) {
                                newY = itemTop;
                            }
                            newY = Math.max(0, Math.min(maxScroll, newY));

                            targetContentY = newY;
                            contentY = newY;
                        }

                        onCurrentIndexChanged: {
                            if (count > 2 && Math.abs(currentIndex - _prevIndex) >= count - 1) {
                                _isWrapJump = true;
                                ensureIndexVisible(currentIndex, true);
                                Qt.callLater(function() { _isWrapJump = false; });
                            } else {
                                ensureIndexVisible(currentIndex, false);
                            }
                            _prevIndex = currentIndex;
                        }

                        onModelChanged: {
                            if (root._suppressScrollReset) {
                                if (targetIndex >= 0 && targetIndex < count) {
                                    if (currentIndex !== targetIndex) currentIndex = targetIndex;
                                    ensureIndexVisible(currentIndex, true);
                                    _prevIndex = currentIndex;
                                }
                                return;
                            }
                            _modelResetting = true;
                            var nextIdx = (targetIndex >= 0 && targetIndex < count) ? targetIndex : 0;
                            _prevIndex = nextIdx;
                            targetContentY = 0;
                            contentY = 0;
                            if (targetIndex >= 0 && targetIndex < count && currentIndex !== targetIndex) {
                                currentIndex = targetIndex;
                            }
                            Qt.callLater(function() { _modelResetting = false; });
                        }

                        Component.onCompleted: {
                            if (targetIndex >= 0 && targetIndex < count && currentIndex !== targetIndex) {
                                currentIndex = targetIndex;
                            }
                            if (currentIndex > 0) {
                                Qt.callLater(function() {
                                    ensureIndexVisible(currentIndex, true);
                                });
                            }
                        }

                        Behavior on contentY {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !gridView._modelResetting && !gridView._isWrapJump
                            SpringAnimation {
                                spring: gridView._rapidScrolling ? 18.0 : 9.5
                                damping: gridView._rapidScrolling ? 0.85 : 0.70
                                mass: 0.65
                                epsilon: 0.50
                            }
                        }

                        Timer {
                            id: gridRapidTimer
                            interval: 100
                            onTriggered: {
                                gridView._rapidScrolling = false;
                                gridView._wheelBurstCount = 0;
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            propagateComposedEvents: true
                            onWheel: function(wheel) {
                                var now = Date.now();
                                var dt = now - gridView._lastWheelTime;
                                gridView._lastWheelTime = now;
                                if (dt < 45) {
                                    gridView._wheelBurstCount++;
                                    if (gridView._wheelBurstCount >= 4) {
                                        gridView._rapidScrolling = true;
                                        gridRapidTimer.restart();
                                    }
                                } else {
                                    gridView._wheelBurstCount = 0;
                                    gridView._rapidScrolling = false;
                                }

                                if (gridView.count <= 0) { wheel.accepted = false; return; }
                                if (wheel.angleDelta.y !== 0) {
                                    var cols = Math.max(1, root.gridColumns);
                                    var totalRows = Math.ceil(gridView.count / cols);
                                    var totalContentH = totalRows * gridView.cellHeight;
                                    var maxScroll = Math.max(0, totalContentH - gridView.height);
                                    var curIdx = gridView.currentIndex;
                                    var cursorX = Math.max(0, Math.min(gridView.width - 1, wheel.x));
                                    var cursorY = Math.max(0, Math.min(gridView.height - 1, wheel.y));

                                    var pt = gridView.mapToItem(null, wheel.x, wheel.y);
                                    gridView.lastGlobalX = pt.x;
                                    gridView.lastGlobalY = pt.y;
                                    gridView.mouseNavActive = true;

                                    if (maxScroll > 0) {
                                        var steps = Math.max(1, Math.round(Math.abs(wheel.angleDelta.y) / 120));
                                        var scrollDelta = steps * gridView.cellHeight;
                                        if (wheel.angleDelta.y < 0) {
                                            var newT = Math.min(maxScroll, gridView.targetContentY + scrollDelta);
                                            if (newT !== gridView.targetContentY) {
                                                gridView.targetContentY = newT;
                                                gridView.contentY = newT;
                                                var r1 = root._findNearestSelectableIndex(gridView.getItemIndexAt(cursorX, newT + cursorY), 1);
                                                if (r1 >= 0) root.selectedIndex = r1;
                                            } else {
                                                root._moveSelectionBy(1);
                                            }
                                        } else {
                                            var newTUp = Math.max(0, gridView.targetContentY - scrollDelta);
                                            if (newTUp !== gridView.targetContentY) {
                                                gridView.targetContentY = newTUp;
                                                gridView.contentY = newTUp;
                                                var r2 = root._findNearestSelectableIndex(gridView.getItemIndexAt(cursorX, newTUp + cursorY), -1);
                                                if (r2 >= 0) root.selectedIndex = r2;
                                            } else {
                                                root._moveSelectionBy(-1);
                                            }
                                        }
                                    } else {
                                        root._moveSelectionBy(wheel.angleDelta.y < 0 ? 1 : -1);
                                    }
                                    wheel.accepted = true;
                                } else {
                                    wheel.accepted = false;
                                }
                            }
                            onClicked: function(mouse) { mouse.accepted = false; }
                        }

                        ScrollBar.vertical: CustomScrollBar {
                            id: gridSb
                            thickness: 3
                            gap: 3
                            thumbOpacity: 0.65
                            interactive: false
                            suppressed: !(shell && shell.scrollbarReady)
                        }

                        delegate: Item {
                            id: cellWrap
                            required property var modelData
                            required property int index

                            readonly property var gridItem: modelData || ({})
                            readonly property bool isSel: index === root.selectedIndex
                            readonly property bool isMarked: root.multiSelect && root.selectedValues.indexOf(gridItem.value) !== -1
                            readonly property bool isImage: gridItem.isImage === true
                            readonly property bool isActiveRow: gridItem.active === true
                            readonly property bool isUrgentRow: gridItem.urgent === true
                            readonly property bool isNonSelectable: gridItem.nonselectable === true
                            readonly property bool hasIcon: !isImage && (gridItem.icon || "") !== ""
                            readonly property bool hasSubtitle: (gridItem.subtitle || "") !== ""
                            readonly property bool isThemeSvg: (gridItem.icon || "").indexOf("/") !== 0
                                && (gridItem.icon || "").indexOf("file://") !== 0
                                && (gridItem.icon || "").toLowerCase().endsWith(".svg")
                            readonly property bool shouldColorizeIcon: Boolean(gridItem.iconColor)
                                || (root._iconsColorizeMode === 1)
                                || (root._iconsColorizeMode === -1 && isThemeSvg && (isSel || isUrgentRow || isActiveRow))
                            readonly property color iconTintColor: gridItem.iconColor
                                ? ((isSel && root.effectiveHighContrast) ? Theme.readableOn(gridItem.iconColor, Theme.accent, 3.0) : gridItem.iconColor)
                                : (isSel ? root.selectionFgColor(Theme.accent)
                                    : (isUrgentRow ? Theme.danger
                                        : (isActiveRow ? Theme.accent : Theme.text)))
                            readonly property color primaryTextColor: isSel
                                ? root.selectionFgColor(Theme.accent)
                                : (isUrgentRow ? Theme.danger : (isNonSelectable ? Theme.muted : (isActiveRow ? Theme.accent : Theme.text)))
                            readonly property string qTrimmed: root._activeSearchQuery.trim()
                            readonly property bool useMatchHighlight: !root.customMarkup && qTrimmed !== ""
                            readonly property string highlightHex: String(isSel ? root.selectionFgColor(Theme.accent) : Theme.accent)

                            width: gridView.cellWidth
                            height: gridView.cellHeight
                            opacity: isNonSelectable ? 0.55 : 1.0

                            Rectangle {
                                id: cellCard
                                anchors.fill: parent
                                anchors.margins: 3
                                radius: root.effectiveHighlightRadius
                                clip: true
                                color: {
                                    if (!isSel && gridView.mouseNavActive && cellHov.containsMouse && !isNonSelectable) {
                                        return Theme.tint(Theme.text, 0.07);
                                    }
                                    if (!isSel && isUrgentRow) return Theme.tint(Theme.danger, 0.14);
                                    if (!isSel && isActiveRow) return Theme.tint(Theme.accent, 0.10);
                                    if (!isSel) return Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.03);
                                    return "transparent";
                                }
                                border.width: (!isSel && isActiveRow) ? 1 : 0
                                border.color: isActiveRow ? Theme.tint(Theme.accent, 0.35) : "transparent"

                                Behavior on color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 100 }
                                }

                                HoverHandler { id: cellHov }

                                // Visual media / icon area
                                Item {
                                    id: cellVisual
                                    anchors {
                                        top: parent.top; topMargin: 8
                                        left: parent.left; leftMargin: 8
                                        right: parent.right; rightMargin: 8
                                        bottom: cellLabels.top; bottomMargin: 6
                                    }
                                    visible: isImage || hasIcon

                                    ClippingRectangle {
                                        visible: isImage
                                        anchors.fill: parent
                                        radius: root.effectiveHighlightRadius > 0 ? Math.max(4, root.effectiveHighlightRadius - 3) : 0
                                        clip: true
                                        color: Theme.tint(Theme.surface, 0.5)

                                        Image {
                                            id: gridThumbImg
                                            anchors.fill: parent
                                            source: isImage ? root.toImageUrl(gridItem.imgPath) : ""
                                            fillMode: Image.PreserveAspectCrop
                                            sourceSize: Qt.size(Math.max(48, Math.round(cellVisual.width)), Math.max(48, Math.round(cellVisual.height)))
                                            smooth: true
                                            mipmap: false
                                            asynchronous: true
                                            cache: false
                                            visible: status === Image.Ready
                                        }

                                        Image {
                                            anchors.centerIn: parent
                                            visible: isImage && gridThumbImg.status !== Image.Ready
                                            width: 36; height: 36
                                            source: Theme.iconsPath + "image.svg"
                                            sourceSize: Qt.size(36, 36)
                                            opacity: 0.5
                                            layer.enabled: root._windowVisible && isImage && gridThumbImg.status !== Image.Ready
                                            layer.effect: MultiEffect {
                                                colorization: 1.0
                                                colorizationColor: Theme.text
                                            }
                                        }
                                    }

                                    Image {
                                        id: gridIcon
                                        visible: hasIcon
                                        anchors.centerIn: parent
                                        width: Math.min(40, Math.max(20, Math.round(Math.max(1, cellVisual.height) * 0.6)))
                                        height: width
                                        source: visible ? root.resolveRowIconSource(gridItem.icon) : ""
                                        sourceSize: Qt.size(width, height)
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                        mipmap: true
                                        layer.enabled: root._windowVisible && gridIcon.visible && (root._iconsColorizeMode !== 0 || Boolean(gridItem.iconColor))
                                        layer.effect: MultiEffect {
                                            colorization: shouldColorizeIcon ? 1.0 : 0.0
                                            colorizationColor: iconTintColor
                                        }
                                    }
                                }

                                // Top-right badges (multi-select / badge)
                                Row {
                                    anchors {
                                        top: parent.top; topMargin: 6
                                        right: parent.right; rightMargin: 6
                                    }
                                    spacing: 4

                                    Rectangle {
                                        visible: !isImage && (gridItem.badge || "") !== ""
                                        height: 18
                                        width: Math.min(gBadgeTxt.implicitWidth + 10, Math.max(36, Math.round(cellCard.width * 0.55)))
                                        clip: true
                                        radius: root.effectiveHighlightRadius === 0 ? 0 : 5
                                        color: gridItem.badgeColor
                                            ? Theme.tint(gridItem.badgeColor, 0.20)
                                            : Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.72)
                                        Text {
                                            id: gBadgeTxt
                                            anchors.centerIn: parent
                                            width: Math.min(implicitWidth, parent.width - 8)
                                            text: gridItem.badge || ""
                                            textFormat: Text.PlainText
                                            elide: Text.ElideRight
                                            horizontalAlignment: Text.AlignHCenter
                                            color: gridItem.badgeColor ? gridItem.badgeColor : Theme.text
                                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeCaption; bold: true }
                                        }
                                    }

                                    Rectangle {
                                        visible: isMarked
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 10; height: 10; radius: 5
                                        color: isSel ? root.selectionFgColor(Theme.accent) : Theme.accent
                                        border.width: 1
                                        border.color: Theme.surface
                                    }
                                }

                                // Text labels
                                Column {
                                    id: cellLabels
                                    anchors {
                                        left: parent.left; leftMargin: 8
                                        right: parent.right; rightMargin: 8
                                        bottom: (isImage || hasIcon) ? parent.bottom : undefined
                                        bottomMargin: (isImage || hasIcon) ? 8 : 0
                                        verticalCenter: (isImage || hasIcon) ? undefined : parent.verticalCenter
                                    }
                                    spacing: 1

                                    Text {
                                        width: parent.width
                                        text: useMatchHighlight
                                            ? MatchUtils.highlightMatches(gridItem.display || "", root._activeSearchQuery, root.matchMode, root.tokenize, root.ignoreAccents, highlightHex)
                                            : (gridItem.display || "")
                                        color: primaryTextColor
                                        horizontalAlignment: Text.AlignHCenter
                                        elide: Text.ElideRight
                                        maximumLineCount: (isImage || hasIcon) ? 1 : 2
                                        wrapMode: (isImage || hasIcon) ? Text.NoWrap : Text.Wrap
                                        textFormat: root.customMarkup ? Text.RichText : (useMatchHighlight ? Text.StyledText : Text.PlainText)
                                        font {
                                            family: Theme.fontFamily
                                            pixelSize: Theme.fontSizeBody
                                            bold: isSel || isActiveRow
                                        }
                                    }

                                    Text {
                                        visible: hasSubtitle
                                        width: parent.width
                                        text: useMatchHighlight
                                            ? MatchUtils.highlightMatches(gridItem.subtitle || "", root._activeSearchQuery, root.matchMode, root.tokenize, root.ignoreAccents, highlightHex)
                                            : (gridItem.subtitle || "")
                                        color: isSel ? Qt.rgba(primaryTextColor.r, primaryTextColor.g, primaryTextColor.b, 0.78) : Theme.muted
                                        horizontalAlignment: Text.AlignHCenter
                                        elide: Text.ElideRight
                                        textFormat: root.customMarkup ? Text.RichText : (useMatchHighlight ? Text.StyledText : Text.PlainText)
                                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeCaption }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: isNonSelectable ? Qt.ArrowCursor : Qt.PointingHandCursor
                                    hoverEnabled: !isNonSelectable
                                    onEntered: {
                                        if (!isNonSelectable) gridView.handleItemEnter(index);
                                    }
                                    onExited: gridView.handleItemExit(index)
                                    onPositionChanged: (mouse) => {
                                        if (!isNonSelectable) gridView.handleItemHover(index, mouse, this);
                                    }
                                    onClicked: {
                                        if (isNonSelectable) return;
                                        root.selectedIndex = index;
                                        root.launchSelected();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

    }

    LauncherPreviewPopup {
        id: previewPopup
        shell: root.shell
        active: (root._ownsShell || root._fadingOut)
            && root._sessionOpen
            && root.customFormat !== "f"
            && root.filteredItems.length > 0
            && (root.previewCmd !== "" || root._currentItemHasStaticPreview)
        ready: true
        mode: root._previewEffectiveMode
        imageSource: root._previewImageSource
        textContent: root._previewTextContent
        title: root._previewTitle
        subtitle: root._previewSubtitle
        position: root.previewPos
        previewWidth: root.previewWidth
        previewHeight: root.previewHeight
        bgOpacity: root.effectiveBgOpacity
        bodyOpacity: root._bodyOpacity
        cornerRadius: root.effectiveExpandedRadius
    }

    Component.onDestruction: {
        root._destroyed = true;
        socketArmTimer.stop();
        root._stopAllWork();
        if (!root._resultSent) {
            _flushWaitSocketsPayload("cancelled", "", 1);
        }
    }
}
