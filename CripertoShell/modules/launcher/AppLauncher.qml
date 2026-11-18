// ─────────────────────────────────────────────────────────────────────────────
// AppLauncher.qml  ─── Lanzador de aplicaciones (componente embebido)
// REFACTOR:
//   Antes: ShellRoot independiente, lanzado con `qs -p`. Cada apertura iniciaba
//   un proceso qs nuevo + cargaba caché → ~300-500ms de delay.
//   Ahora: Scope embebido en shell.qml. Caché y procesos auxiliares se cargan
//   1× al arranque del shell. Apertura es instantánea (toggle de visible).
//   Trigger: qs ipc call panel launcher  (definido en shell.qml)
// CONTROLES:
//   Escribir          Buscar apps
//   ↑ / ↓  o  Scroll  Navegar resultados
//   Enter / send      Lanzar app seleccionada
//   Clic en ítem      Lanzar esa app
//   Escape / clic fuera  Cerrar (oculta, no destruye)
// ─────────────────────────────────────────────────────────────────────────────

import CripertoShell 1.0
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland

Scope {
    id: root

    // ── Soporte Multi-Monitor Dinámico ────────────────────────────────────────
    property ShellScreen targetScreen: null
    property ShellScreen pendingTargetScreen: null
    property real monitorOpacity: 1.0
    property bool _windowVisible: false
    readonly property bool hasFullscreenWindow: (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.hasFullscreen) ? true : false

    onHasFullscreenWindowChanged: {
        if (_windowVisible && searchInput) {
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
            root._windowVisible = false;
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
            if (root.active) {
                root._windowVisible = true;
                root.monitorOpacity = 1.0;
                Qt.callLater(function() {
                    if (searchInput) searchInput.forceActiveFocus();
                });
            }
        }
    }

    Connections {
        target: HyprlandEvents
        enabled: root.active
        function onFocusedMonChanged() {
            if (root.active && !migrateTimer.running && !remapTimer.running) {
                var focused = root.resolveFocusedScreen();
                if (root.isDifferentMonitor(focused)) {
                    root.migrateToMonitor(focused);
                }
            }
        }
    }

    // Ícono de ítem de lista: usa la cadena COMPLETA de candidatos de
    // AppService.iconCandidates() (appId directo → window-class →
    // variantes de nombre → tema activo vía IconResolver → hicolor),
    // la misma que usa AppIcon.qml. AppService.resolveIcon() (legado)
    // sólo probaba el nombre literal del campo Icon= del .desktop, sin
    // variantes ni fallback real — por eso caía directo al ícono default
    // apenas ese nombre no calzaba exacto con un archivo indexado.
    function resolveAppIcon(entry) {
        if (!entry) return ""
        var cands = AppService.iconCandidates(entry.id || entry.icon || "")
        return cands.length > 0 ? cands[0] : ""
    }

    // Normaliza el texto quitando acentos y signos de puntuación comunes
    function cleanText(str) {
        if (!str) return "";
        return str.normalize("NFD")
                  .replace(/[\u0300-\u036f]/g, "")
                  .toLowerCase()
                  .replace(/[.,\/#!$%\^&\*;:{}=\-_`~()]/g, "");
    }


    // Calculadora y búsqueda (estado local del launcher)

    // ── Visibilidad: toggle vía IPC ───────────────────────────────────────────
    property bool active: false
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
                root._scrollbarReady = true;
            }
        }
    }

    onActiveChanged: {
        if (active) {
            root._scrollbarReady = false;
            scrollbarCooldownTimer.restart();
        } else {
            root._scrollbarReady = false;
            scrollbarCooldownTimer.stop();
        }
    }

    // ── Lockfiles para exclusión mutua con otros launchers ────────────────────
    readonly property string _xdgDir: Quickshell.env("XDG_RUNTIME_DIR") || "/dev/shm"
    readonly property string lockFile: _xdgDir + "/qs-app-launcher.lock"
    readonly property string otherLockFile: _xdgDir + "/qs-custom-launcher.lock"
    // ── Estado Apps ───────────────────────────────────────────────────────────
    property var baseFiltered: []
    property var filteredApps: []
    property int selectedIndex: 0
    property int selectedActionIndex: 0
    property string calcResult: ""
    property string calcQuery: ""
    readonly property int _deCount: AppService.apps.length

    // ── Estado Bang ─────────────────────────────────────────────────────
    property bool bangMode: false
    property var  currentBangMatch: null

    // ── Estado Clipboard ──────────────────────────────────────────────────────
    property bool clipMode: false
    property var  clipAllItems:      []
    property var  clipFilteredItems: []
    property int  clipSelectedIndex: 0
    property int  clipHoveredIndex:  -1
    property bool _clipPendingRestart: false
    property string activePreviewSource: ""
    property string clipPreviewImagePath: {
        if (!clipMode) return ""
        var idx = clipHoveredIndex >= 0 ? clipHoveredIndex : clipSelectedIndex
        if (idx < 0 || idx >= clipFilteredItems.length) return ""
        var it = clipFilteredItems[idx]
        return (it && it.isImage) ? it.imgPath : ""
    }

    onClipPreviewImagePathChanged: {
        if (!clipMode || clipPreviewImagePath === "") {
            activePreviewSource = ""
            if (clipPreviewDecoder.running) clipPreviewDecoder.running = false
            return
        }
        var idx = clipHoveredIndex >= 0 ? clipHoveredIndex : clipSelectedIndex
        if (idx < 0 || idx >= clipFilteredItems.length) {
            activePreviewSource = ""
            if (clipPreviewDecoder.running) clipPreviewDecoder.running = false
            return
        }
        var it = clipFilteredItems[idx]
        if (!it || !it.isImage) {
            activePreviewSource = ""
            if (clipPreviewDecoder.running) clipPreviewDecoder.running = false
            return
        }
        clipPreviewDecoder.decode(it.clipId, it.imgPath)
    }

    // Recarga cliphist cada vez que se entra en modo clipboard (manteniendo caché en memoria)
    onClipModeChanged: {
        if (clipMode) {
            clipSelectedIndex = 0
            clipHoveredIndex  = -1
            if (clipAllItems.length > 0) {
                clipFilteredItems = clipAllItems.slice()
            }
            if (clipListProc.running) {
                clipListProc.running = false
                _clipPendingRestart = true
            } else {
                _clipPendingRestart = false
                clipListProc.running = true
            }
        } else {
            activePreviewSource = ""
            if (clipPreviewDecoder.running) clipPreviewDecoder.running = false
        }
    }

    // ── Config clipboard ──────────────────────────────────────────────────────
    // AppService (singleton) lee applauncher.conf y expone previewPosition,
    // previewWidth, previewHeight, showShortcutHint. Acá solo bindeamos.
    QtObject {
        id: _clipConf
        readonly property string previewPosition:  AppService.preview_position
        readonly property int    previewWidth:     AppService.preview_width
        readonly property int    previewHeight:    AppService.preview_height
        readonly property bool   showShortcutHint: AppService.show_shortcut_hint
    }

    // ── Helpers clipboard ─────────────────────────────────────────────────────
    readonly property int clipRowH:       44
    readonly property int clipMaxVisible: 12

    function formatImageMeta(meta) {
        var s = String(meta || "").trim()
        if (s.slice(0,2)  === "[[") s = s.slice(2).trim()
        if (s.slice(-2)   === "]]") s = s.slice(0,-2).trim()
        if (s.slice(0,11) === "binary data") s = s.slice(11).trim()
        return s || "imagen"
    }

    function clipFilterItems(query) {
        clipHoveredIndex = -1
        if (resultsList) {
            resultsList.mouseNavActive = false
        }
        if (!query || query.trim() === "") {
            clipFilteredItems = clipAllItems.slice()
            clipSelectedIndex = 0
            clipFilteredItemsChanged()
            return
        }
        var q = cleanText(query)
        var tokens = q.split(/\s+/).filter(t => t.length > 0)
        var res = []
        for (var i = 0; i < clipAllItems.length; i++) {
            var it = clipAllItems[i]
            var hay = (it && it.cleanHay !== undefined) ? it.cleanHay : cleanText(it.display + " " + it.meta)
            var ok = true
            for (var t = 0; t < tokens.length; t++)
                if (hay.indexOf(tokens[t]) === -1) { ok = false; break }
            if (ok) res.push(it)
        }
        clipFilteredItems = res
        clipSelectedIndex = 0
        clipFilteredItemsChanged()
    }

    function clipRunWithSelected(cmd) {
        if (clipFilteredItems.length === 0) return
        var idx  = Math.max(0, Math.min(clipSelectedIndex, clipFilteredItems.length - 1))
        var item = clipFilteredItems[idx]
        Quickshell.execDetached(["/bin/sh", "-c",
            "printf '%s\\n' \"$0\" | sh -c \"$1\"", item.value, cmd])
        root.hide()
    }
    function clipLaunchSelected() { clipRunWithSelected("cliphist decode | wl-copy") }
    function clipDeleteSelected() {
        if (clipFilteredItems.length > 0) {
            var idx = Math.max(0, Math.min(clipSelectedIndex, clipFilteredItems.length - 1))
            var item = clipFilteredItems[idx]
            if (item && item.isImage && item.imgPath) {
                Quickshell.execDetached(["rm", "-f", item.imgPath])
            }
        }
        clipRunWithSelected("cliphist delete")
    }
    function clipWipeAll() {
        Quickshell.execDetached(["rm", "-rf", "/tmp/qs-cliphist-preview"])
        clipRunWithSelected("cliphist wipe")
    }

    // ── Estado Emojis ─────────────────────────────────────────────────────────
    property bool emojiMode:           false
    property int  emojiActiveCategory: 1
    property var  emojiFilteredItems:  []
    property int  emojiSelectedIndex:  0
    property var  emojiRecentList:     []
    readonly property string emojiRecentFile: (Quickshell.env("XDG_CACHE_HOME") || ((Quickshell.env("HOME") || "") + "/.cache")) + "/quickshell/emoji_recent.txt"

    readonly property var skinToneNames: root.emojiMode ? [
        I18n.t("emoji.skin.light", "Claro"),
        I18n.t("emoji.skin.medium_light", "Medio claro"),
        I18n.t("emoji.skin.medium", "Medio"),
        I18n.t("emoji.skin.medium_dark", "Medio oscuro"),
        I18n.t("emoji.skin.dark", "Oscuro")
    ] : []

    property real _lastEmojiSelfWriteMs: 0

    FileView {
        id: emojiRecentFileView
        path: root.emojiMode ? root.emojiRecentFile : ""
        preload: root.emojiMode
        watchChanges: root.emojiMode
        printErrors: false
        onLoaded: {
            var raw = text() || ""
            var lines = raw.split("\n")
            var list = []
            for (var i = 0; i < lines.length; i++) {
                var s = lines[i].trim().replace(/\\n/g, "").replace(/\\r/g, "")
                if (s !== "") {
                    var it = root.buildEmojiItem(s)
                    if (it && it.emoji) {
                        var exists = false
                        for (var j = 0; j < list.length; j++) {
                            if (list[j].emoji === it.emoji) { exists = true; break }
                        }
                        if (!exists && list.length < 32) {
                            list.push(it)
                        }
                    }
                }
            }
            root.emojiRecentList = list
        }
        onLoadFailed: {
            root.emojiRecentList = []
        }
        onFileChanged: {
            if (Date.now() - root._lastEmojiSelfWriteMs > 1000) {
                reload()
            }
        }
    }

    EmojiData {
        id: emojiData
    }

    onEmojiModeChanged: {
        if (emojiMode) {
            I18n.ensureEmojiLoaded()
            emojiRecentFileView.reload()
            emojiSelectedIndex = 0
            selectedActionIndex = 0
            emojiFilterItems(searchInput.text.startsWith(";") ? searchInput.text.slice(1) : "")
        }
    }

    Connections {
        target: I18n
        enabled: root.emojiMode
        function on_AEmojiChanged() {
            if (!root.emojiMode) return
            emojiRecentFileView.reload()
            emojiFilterItems(searchInput.text.startsWith(";") ? searchInput.text.slice(1) : "")
        }
        function on_FEmojiChanged() {
            if (!root.emojiMode) return
            emojiRecentFileView.reload()
            emojiFilterItems(searchInput.text.startsWith(";") ? searchInput.text.slice(1) : "")
        }
    }

    function cleanEmojiQuery(str) {
        if (!str) return "";
        return str.normalize("NFD")
                  .replace(/[\u0300-\u036f]/g, "")
                  .toLowerCase()
                  .replace(/[;:_]/g, " ")
                  .replace(/[.,\/#!$%\^&\*{}|=\-`~()]/g, "")
                  .trim();
    }

    function buildEmojiItem(ch) {
        if (!ch) return null
        var cleanCh = String(ch).trim().replace(/\\n/g, "").replace(/\\r/g, "")
        if (!cleanCh) return null
        var activeItems = (I18n.strings && I18n.strings.emoji && I18n.strings.emoji.items) ? I18n.strings.emoji.items : {}
        var enItems = (I18n.stringsFallback && I18n.stringsFallback.emoji && I18n.stringsFallback.emoji.items) ? I18n.stringsFallback.emoji.items : {}

        var baseEmoji = cleanCh.replace(/[\uD83C][\uDFFB-\uDFFF]/g, "")
        var entry = activeItems[cleanCh] || activeItems[baseEmoji] || enItems[cleanCh] || enItems[baseEmoji] || {}
        var trName = entry.name || (enItems[cleanCh] ? enItems[cleanCh].name : (enItems[baseEmoji] ? enItems[baseEmoji].name : "")) || ""
        var origName = entry.orig || (enItems[cleanCh] ? enItems[cleanCh].orig : (enItems[baseEmoji] ? enItems[baseEmoji].orig : "")) || ""
        var kws = Array.isArray(entry.kw) ? entry.kw : (enItems[cleanCh] && enItems[cleanCh].kw ? enItems[cleanCh].kw : (enItems[baseEmoji] && enItems[baseEmoji].kw ? enItems[baseEmoji].kw : []))
        var disp = trName ? (trName + (origName ? " :" + origName + ":" : "")) : (origName ? ":" + origName + ":" : cleanCh)
        return {
            isEmoji: true,
            emoji: cleanCh,
            name: disp,
            displayName: disp,
            translatedName: trName,
            origName: origName,
            keywords: kws,
            supportsSkinTone: emojiData ? emojiData.supportsSkinTone(cleanCh) : false
        }
    }

    function emojiFilterItems(query) {
        if (resultsList) resultsList.mouseNavActive = false
        var q = cleanEmojiQuery(query)
        if (q === "") {
            var cat = (emojiData.categories && emojiActiveCategory >= 0 && emojiActiveCategory < emojiData.categories.length)
                ? emojiData.categories[emojiActiveCategory]
                : null
            if (cat && cat.id === "recent") {
                emojiFilteredItems = emojiRecentList.slice()
            } else {
                var catId = cat ? cat.id : "smileys"
                var list = (emojiData.emojiByCategory && emojiData.emojiByCategory[catId]) ? emojiData.emojiByCategory[catId] : []
                var res = []
                for (var i = 0; i < list.length; i++) {
                    res.push(buildEmojiItem(list[i]))
                }
                emojiFilteredItems = res
            }
            emojiSelectedIndex = 0
            emojiFilteredItemsChanged()
            return
        }

        var activeItems = (I18n.strings && I18n.strings.emoji && I18n.strings.emoji.items) ? I18n.strings.emoji.items : {}
        var enItems = (I18n.stringsFallback && I18n.stringsFallback.emoji && I18n.stringsFallback.emoji.items) ? I18n.stringsFallback.emoji.items : {}
        var tokens = q.split(/\s+/).filter(t => t.length > 0)
        var scored = []
        var catKeys = ["smileys","animals","food","activities","travel","objects","symbols","flags"]

        for (var c = 0; c < catKeys.length; c++) {
            var emList = (emojiData.emojiByCategory && emojiData.emojiByCategory[catKeys[c]]) ? emojiData.emojiByCategory[catKeys[c]] : []
            for (var i = 0; i < emList.length; i++) {
                var ch = emList[i]
                var entry = activeItems[ch] || enItems[ch] || {}
                var trName = cleanEmojiQuery(entry.name || (enItems[ch] ? enItems[ch].name : "") || "")
                var origName = cleanEmojiQuery(entry.orig || (enItems[ch] ? enItems[ch].orig : "") || "")
                var kws = (Array.isArray(entry.kw) ? entry.kw : []).map(cleanEmojiQuery)

                var score = 0
                var match = true
                for (var t = 0; t < tokens.length; t++) {
                    var tok = tokens[t]
                    var tokScore = 0
                    if (kws.indexOf(tok) !== -1) {
                        tokScore += 2500
                    }
                    if (origName === tok || (entry.orig && entry.orig.toLowerCase() === tok)) {
                        tokScore += 2000
                    }
                    if (trName === tok) {
                        tokScore += 2000
                    }
                    if (trName.indexOf(tok) === 0) {
                        tokScore += 1000
                    } else if (trName.indexOf(tok) !== -1) {
                        tokScore += 500
                    }
                    if (origName.indexOf(tok) === 0) {
                        tokScore += 800
                    } else if (origName.indexOf(tok) !== -1) {
                        tokScore += 400
                    }
                    for (var k = 0; k < kws.length; k++) {
                        if (kws[k].indexOf(tok) === 0) {
                            tokScore += 600
                        } else if (kws[k].indexOf(tok) !== -1) {
                            tokScore += 200
                        }
                    }
                    if (tokScore === 0) {
                        match = false
                        break
                    }
                    score += tokScore
                }
                if (match) {
                    scored.push({ item: buildEmojiItem(ch), score: score })
                }
            }
        }
        scored.sort((a, b) => b.score - a.score)
        emojiFilteredItems = scored.map(s => s.item)
        emojiSelectedIndex = 0
        emojiFilteredItemsChanged()
    }

    function emojiLaunchSelected(explicitEmoji) {
        if (emojiFilteredItems.length === 0) return
        var idx = Math.max(0, Math.min(emojiSelectedIndex, emojiFilteredItems.length - 1))
        var item = emojiFilteredItems[idx]
        if (!item || !item.emoji) return
        var em = item.emoji
        if (typeof explicitEmoji === "string" && explicitEmoji !== "") {
            em = explicitEmoji
        } else if (item.supportsSkinTone && selectedActionIndex >= 1 && selectedActionIndex <= 5) {
            em = emojiData.applySkinTone(item.emoji, emojiData.skinToneModifiers[selectedActionIndex - 1])
        }

        var recentItem = buildEmojiItem(em) || item
        var newRecent = [recentItem]
        for (var i = 0; i < emojiRecentList.length && newRecent.length < 32; i++) {
            if (emojiRecentList[i].emoji !== em) newRecent.push(emojiRecentList[i])
        }
        emojiRecentList = newRecent
        saveEmojiRecents()

        Quickshell.execDetached(["wl-copy", "--", em])
        root.hide()
    }

    function saveEmojiRecents() {
        var str = emojiRecentList.map(it => it.emoji).join("\n") + "\n"
        root._lastEmojiSelfWriteMs = Date.now()
        try {
            emojiRecentFileView.setText(str)
        } catch (e) {
            Quickshell.execDetached(["/bin/sh", "-c",
                "mkdir -p \"$(dirname \"$2\")\" && printf '%s' \"$1\" > \"$2\"", "_", str, emojiRecentFile])
        }
    }

    function showEmoji(prefill) {
        var focused = resolveFocusedScreen();
        if (active) {
            if (isDifferentMonitor(focused)) {
                migrateToMonitor(focused);
            }
            if (clipMode) {
                var current = searchInput.text;
                searchInput.text = ";" + (current.startsWith(":") ? current.slice(1) : current);
            } else if (!emojiMode) {
                searchInput.text = ";" + searchInput.text;
            } else {
                hide();
                return;
            }
            return;
        }
        var text = (typeof prefill === "string" && prefill !== "") ? ";" + prefill : ";";
        show(text);
    }

    Component.onCompleted: {
        console.log("[AppLauncher] AppService ready:", AppService.ready, "apps:", AppService.apps.length)
        // Precargar caché del portapapeles 1× al arranque del shell para apertura instantánea
        clipListProc.running = true
    }

    Connections {
        target: AppService
        function onEnable_calculatorChanged() {
            if (root.active && !root.clipMode && !root.emojiMode) root.filterApps(searchInput.text)
        }
        function onEnable_bangsChanged() {
            if (root.active && !root.clipMode && !root.emojiMode) root.filterApps(searchInput.text)
        }
    }

    Connections {
        target: I18n
        function onCurrentLanguageChanged() {
            if (root.emojiMode) {
                root.emojiFilterItems(searchInput.text.startsWith(";") ? searchInput.text.slice(1) : "")
            }
        }
    }

    function show(prefill) {
        var focused = resolveFocusedScreen();
        if (active) {
            if (_isClosing) {
                // Abort close animation, re-open
                _isClosing = false;
                _closeAnimTimer.stop();
                _popScale = 1.0;
                _popOpacity = 1.0;
                return;
            }
            if (isDifferentMonitor(focused)) {
                migrateToMonitor(focused);
                if (typeof prefill === "string" && prefill !== "")
                    Qt.callLater(() => { searchInput.text = prefill });
                return;
            }
            // Ya abierto en el mismo monitor: si está en clipMode o emojiMode, quitar el prefijo para ir a modo apps
            if (clipMode) {
                var current = searchInput.text;
                searchInput.text = current.startsWith(":") ? current.slice(1) : current;
            } else if (emojiMode) {
                var current = searchInput.text;
                searchInput.text = current.startsWith(";") ? current.slice(1) : current;
            }
            // Si ya está en modo apps, no hacer nada
            return;
        }
        targetScreen = focused;
        monitorOpacity = 1.0;
        _isClosing = false;
        // Aplicar prefill de forma síncrona ANTES de hacer visible la ventana o evaluar geometrías
        if (typeof prefill === "string") {
            searchInput.text = prefill;
        }
        // Set initial pop state BEFORE making visible
        _popScale = 0.75;
        _popOpacity = 0.0;
        active = true;
        _windowVisible = true;
        // Trigger spring to final values on next frame
        Qt.callLater(function() {
            _popScale = 1.0;
            _popOpacity = 1.0;
            if (searchInput) searchInput.forceActiveFocus();
        });
        if (resultsList) {
            resultsList.mouseNavActive = false;
            resultsList.lastGlobalX = -1;
            resultsList.lastGlobalY = -1;
        }
        lockCheck.running = false;
        lockCheck.running = true;
    }

    function hide() {
        if (_isClosing) return;
        if (!active) return;
        _isClosing = true;
        // Trigger close animation
        _popScale = 0.75;
        _popOpacity = 0.0;
        _closeAnimTimer.restart();
    }

    // Timer that waits for the close animation to (roughly) finish, then does the real cleanup
    Timer {
        id: _closeAnimTimer
        interval: 280
        repeat: false
        onTriggered: root._doHide()
    }

    function _doHide() {
        _isClosing = false;
        active = false;
        _windowVisible = false;
        migrateTimer.stop();
        remapTimer.stop();
        pendingTargetScreen = null;
        monitorOpacity = 1.0;
        searchInput.text = "";
        selectedIndex = 0;
        selectedActionIndex = 0;
        clipMode = false;
        emojiMode = false;
        emojiSelectedIndex = 0;
        emojiFilteredItems = [];
        bangMode = false;
        currentBangMatch = null;
        clipSelectedIndex = 0;
        clipHoveredIndex  = -1;
        activePreviewSource = "";
        if (clipPreviewDecoder.running) clipPreviewDecoder.running = false;
        // Preservar clipAllItems y clipFilteredItems en memoria para apertura caliente e instantánea
        if (resultsList) {
            resultsList.mouseNavActive = false;
            resultsList.lastGlobalX = -1;
            resultsList.lastGlobalY = -1;
        }
        lockWatcher.running = false;
        Quickshell.execDetached(["rm", "-f", lockFile]);
    }

    function toggle() {
        var focused = resolveFocusedScreen();
        if (active) {
            if (isDifferentMonitor(focused)) {
                migrateToMonitor(focused);
                return;
            }
            hide();
        } else {
            show("");
        }
    }

    function showClipboard(prefill) {
        var focused = resolveFocusedScreen();
        if (active) {
            if (isDifferentMonitor(focused)) {
                migrateToMonitor(focused);
            }
            // Ya abierto: si está en modo emoji, cambiar ";" por ":" para ir a clipboard
            if (emojiMode) {
                var current = searchInput.text;
                searchInput.text = ":" + (current.startsWith(";") ? current.slice(1) : current);
            } else if (!clipMode) {
                searchInput.text = ":" + searchInput.text;
            } else {
                // Si ya está en clipMode, refrescar novedades de cliphist en background
                if (!clipListProc.running) clipListProc.running = true;
            }
            return;
        }
        var text = (typeof prefill === "string" && prefill !== "") ? ":" + prefill : ":";
        show(text);
    }

    // ── Calculadora: reconstruir filteredApps = baseFiltered + [calcItem?] + [bangItem?] ────
    function rebuildFiltered() {
        var res = baseFiltered.slice();
        if (AppService.enable_calculator && calcResult !== "")
            res.push({
            "name": "Copiar resultado: " + calcResult,
            "calcValue": calcResult,
            "isCalc": true,
            "command": [],
            "icon": "",
            "runInTerminal": false
        });

        // Inyectar elemento de bang si hay coincidencia
        if (AppService.enable_bangs && currentBangMatch && !currentBangMatch.partial) {
            var bang = currentBangMatch.bang
            var iconPath = AppService.bangIconPath(bang.prefix)
            res.unshift({
                "name": I18n.t("launcher.bang.open_in") + " " + bang.name,
                "isBang": true,
                "bangData": currentBangMatch,
                "command": [],
                "icon": "",
                "bangIconPath": iconPath,
                "runInTerminal": false
            })
        }

        filteredApps = res;
        filteredAppsChanged();
    }

    // ── Filtrar apps ──────────────────────────────────────────────────────────
    function filterApps(query) {
        calcResult = "";
        calcDebounce.stop();
        if (resultsList) {
            resultsList.mouseNavActive = false;
        }
        if (query === "") {
            baseFiltered = [];
            filteredApps = [];
            selectedIndex = 0;
            currentBangMatch = null;
            bangMode = false;
            filteredAppsChanged();
            return;
        }

        // ── Detectar bang mode ─────────────────────────────────────────────
        if (AppService.enable_bangs && query.startsWith("!")) {
            var bm = AppService.matchBang(query)
            if (bm !== null) {
                if (!bm.partial) {
                    var sameBang = currentBangMatch !== null &&
                                   currentBangMatch.bang.prefix === bm.bang.prefix
                    currentBangMatch = bm
                    bangMode = true
                    if (sameBang) {
                        if (filteredApps.length > 0 && filteredApps[0].isBang) {
                            filteredApps[0].bangData = bm
                        }
                        return
                    }
                    baseFiltered = []
                    selectedIndex = 0
                    rebuildFiltered()
                    return
                } else {
                    currentBangMatch = null
                    bangMode = false
                }
            } else {
                currentBangMatch = null
                bangMode = false
            }
        } else {
            currentBangMatch = null
            bangMode = false
        }

        // Si la query es exactamente un espacio simple (" "), ordenar todas las apps alfabéticamente
        if (query === " ") {
            var allSorted = AppService.apps.slice();
            allSorted.sort((a, b) => {
                var nameA = (a && a.name) ? String(a.name) : "";
                var nameB = (b && b.name) ? String(b.name) : "";
                var cmp = nameA.localeCompare(nameB, undefined, { sensitivity: "base", numeric: true });
                return cmp !== 0 ? cmp : nameA.localeCompare(nameB);
            });
            baseFiltered = allSorted;
        } else {
            // Filtrado insensible a acentos y puntuación para apps
            var q = cleanText(query);
            if (q === "") {
                baseFiltered = AppService.apps.slice();
            } else {
                var tokens = q.split(/\s+/).filter(t => t.length > 0);
                var scoredResults = [];
                for (var i = 0; i < AppService.apps.length; i++) {
                    var app = AppService.apps[i];
                    var score = 0;
                    var appName = cleanText(app.name || "");
                    var appComment = cleanText(app.comment || "");
                    var appExec = cleanText(app.exec || "");
                    var meta = (app && app.id && AppService.appMeta) ? (AppService.appMeta[app.id] || {}) : {};
                    var appGeneric = cleanText(meta.generic || app.generic || "");
                    var appKw = cleanText((meta.kw || []).join(" "));
                    
                    var match = true;
                    for (var t = 0; t < tokens.length; t++) {
                        var token = tokens[t];
                        var nameIdx = appName.indexOf(token);
                        if (nameIdx !== -1) {
                            if (nameIdx === 0) score += 1000; // Coincidencia al inicio
                            else score += 500;                 // Subcadena
                        } else if (appGeneric.indexOf(token) !== -1) {
                            score += 300;
                        } else if (appKw.indexOf(token) !== -1) {
                            score += 200;
                        } else if (appComment.indexOf(token) !== -1) {
                            score += 100;
                        } else if (appExec.indexOf(token) !== -1) {
                            score += 50;
                        } else {
                            match = false;
                            break;
                        }
                    }
                    if (match) {
                        scoredResults.push({ app: app, score: score });
                    }
                }
                
                // Ordenar por score descendente (las mejores coincidencias primero)
                scoredResults.sort((a, b) => b.score - a.score);
                baseFiltered = scoredResults.map(r => r.app);
            }
        }

        selectedIndex = 0;
        rebuildFiltered();

        // El cálculo matemático mantiene la query original para preservar operadores
        if (AppService.enable_calculator) {
            var rawQ = query.toLowerCase().trim();
            if (looksLikeMath(rawQ)) {
                calcQuery = rawQ;
                calcDebounce.restart();
            }
        }
    }

    function looksLikeMath(q) {
        if (/\b(sqrt|sin|cos|tan|log|exp|abs|pi)\b/i.test(q))
            return true;

        return /\d/.test(q);
    }

    function launchSelected() {
        if (filteredApps.length === 0)
            return ;

        var idx = Math.max(0, Math.min(selectedIndex, filteredApps.length - 1));
        var app = filteredApps[idx];
        if (app.isBang) {
            AppService.openBang(app.bangData.bang, app.bangData.query);
            root.hide();
            return;
        }
        if (app.isCalc) {
            wlCopyProc.valueToCopy = app.calcValue;
            wlCopyProc.running = true;
            return ;
        }
        AppService.launch(app);
        root.hide();
    }

    // envDetect, xdgFilterProc, terminalDetect, launchProc → movidos a AppService

    Timer {
        id: calcDebounce

        interval: 300
        repeat: false
        onTriggered: {
            if (calcQuery !== "") {
                qalcProc.qInput = calcQuery;
                qalcProc.running = true;
            }
        }
    }

    Process {
        id: qalcProc

        property string qInput: ""

        command: ["qalc", "-t", qInput]
        running: false

        stdout: SplitParser {
            onRead: (line) => {
                var r = line.trim();
                if (r !== "" && /[\d.]/.test(r) && !/error|undefined|warning/i.test(r)) {
                    calcResult = r;
                    rebuildFiltered();
                }
            }
        }

    }

    Process {
        id: wlCopyProc

        property string valueToCopy: ""

        command: ["wl-copy", valueToCopy]
        running: false
        onRunningChanged: {
            if (!running && valueToCopy !== "")
                root.hide();

        }
    }

    // ── Lockfile Processes ────────────────────────────────────────────────────
    Process {
        id: lockCheck

        command: ["/bin/sh", "-c", "rm -f " + lockFile + "; touch " + lockFile + "; rm -f " + otherLockFile + "; echo new"]
        running: false

        stdout: SplitParser {
            onRead: (line) => {
                if (line.trim() === "new")
                    lockWatcher.running = true;

            }
        }

    }

    Process {
        id: lockWatcher
        command: ["/bin/sh", "-c", "exec inotifywait -e delete_self " + lockFile + " 2>/dev/null"]
        running: false
        onExited: (code, status) => { if (root.active) root.hide() }
    }

    // ── Procesos Clipboard ────────────────────────────────────────────────────
    Process {
        id: clipListProc
        command: ["cliphist", "list"]
        running: false

        property var _incomingBuffer: []

        onStarted: {
            _incomingBuffer = []
        }

        stdout: SplitParser {
            onRead: line => {
                if (!line) return
                var tabIdx = line.indexOf("\t")
                if (tabIdx < 0) return
                var id = line.substring(0, tabIdx)
                var content = line.substring(tabIdx + 1)
                var isImage = false
                var ext = ""
                if (content.indexOf("[[ binary data ") === 0) {
                    var m = content.match(/png|jpeg|jpg|webp|gif/)
                    if (m) {
                        isImage = true
                        ext = m[0]
                    }
                }
                var clean = root.cleanText(content)
                clipListProc._incomingBuffer.push({
                    isImage: isImage,
                    clipId: id,
                    clipExt: ext,
                    imgPath: isImage ? ("/tmp/qs-cliphist-preview/" + id + "." + ext) : "",
                    display: content,
                    meta: content,
                    cleanHay: clean,
                    value: line
                })

                // Fast-path arranque en frío: si la lista está completamente vacía,
                // pintar de inmediato las primeras 16 filas para respuesta visual instantánea.
                if (root.clipAllItems.length === 0 && clipListProc._incomingBuffer.length === 16) {
                    root.clipAllItems = clipListProc._incomingBuffer.slice()
                    root.clipFilterItems(searchInput.text.startsWith(":") ? searchInput.text.slice(1) : "")
                }
            }
        }
        onExited: {
            if (_incomingBuffer.length > 0) {
                root.clipAllItems = _incomingBuffer
                root.clipFilterItems(searchInput.text.startsWith(":") ? searchInput.text.slice(1) : "")
            }
            _incomingBuffer = []

            if (root._clipPendingRestart) {
                root._clipPendingRestart = false
                running = true
            }
        }
    }

    Process {
        id: clipPreviewDecoder
        running: false

        function decode(clipId, path) {
            if (!clipId || !path) return
            exec(["/bin/sh", "-c",
                'mkdir -p /tmp/qs-cliphist-preview || exit 1; if [ -s "$1" ]; then printf "%s\\n" "$1"; exit 0; fi; case "$0" in *[[:space:]]*) id="${0%%[[:space:]]*}";; *) id="$0";; esac; cliphist decode "$id" > "$1"; if [ -s "$1" ]; then printf "%s\\n" "$1"; else rm -f "$1"; exit 1; fi',
                clipId, path])
        }

        stdout: SplitParser {
            onRead: line => {
                var finishedPath = line.trim()
                if (finishedPath !== "" && finishedPath === root.clipPreviewImagePath) {
                    root.activePreviewSource = "file://" + finishedPath
                }
            }
        }
    }


    // ── Ventana ───────────────────────────────────────────────────────────────
    PanelWindow {
        id: win

        screen: root.targetScreen ?? root.resolveFocusedScreen()
        visible: root._windowVisible
        // Overlay: siempre encima de todo, visible en todos los workspaces
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: (root._windowVisible && !root._isClosing) ? (root.hasFullscreenWindow ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand) : WlrKeyboardFocus.None
        WlrLayershell.namespace: AppService.effectiveBgOpacity < 0.50 ? "qsf-app-launcher" : "qs-app-launcher"
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        // Focus al input cada vez que se muestra
        onVisibleChanged: {
            if (visible) {
                searchInput.forceActiveFocus();
                Qt.callLater(function() {
                    if (searchInput) searchInput.forceActiveFocus();
                });
            } else {
                if (win.activeFocusItem) {
                    win.activeFocusItem.focus = false;
                }
            }
        }

        // Pantalla completa transparente → permite detectar clic fuera
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        // ── Fondo: clic fuera de la píldora cierra el launcher ────────────────
        MouseArea {
            anchors.fill: parent
            onClicked: {
                if (sharedContextMenu.visible) {
                    sharedContextMenu.close()
                } else {
                    root.hide()
                }
            }
        }

        // ── Píldora centrada ─────────────────────────────────────────────────
        Item {
            id: pill

            anchors.centerIn: parent
            width: 560
            height: card.height
            opacity: root.monitorOpacity * root._popOpacity
            scale: root._popScale

            Behavior on scale {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                SpringAnimation {
                    spring:  10.00
                    damping: 0.65
                    mass:    1.00
                    epsilon: 0.01
                }
            }

            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation {
                    duration: 180
                    easing.type: Easing.OutCubic
                }
            }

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

                readonly property int pillH: 56
                readonly property int maxVisible: 8
                readonly property int itemH: 48
                readonly property int emojiCatBarH: 42
                readonly property int activeLen: clipMode ? clipFilteredItems.length : (emojiMode ? emojiFilteredItems.length : filteredApps.length)
                readonly property int activeRowH: clipMode ? clipRowH : itemH
                readonly property int resultsH: {
                    if (emojiMode) {
                        var count = Math.min(Math.max(activeLen, 1), maxVisible)
                        return emojiCatBarH + count * activeRowH + 16
                    }
                    if (activeLen > 0) {
                        return Math.min(activeLen, clipMode ? clipMaxVisible : maxVisible) * activeRowH + (clipMode && _clipConf.showShortcutHint ? 38 : 16)
                    }
                    return 0
                }
                readonly property int verticalGap: Math.round(win.height / 8)
                readonly property int maxCardH: Math.max(200, win.height - 2 * verticalGap)

                width: parent.width
                height: Math.min(pillH + resultsH, maxCardH)
                radius: (card.activeLen > 0 || emojiMode) ? AppService.effectiveExpandedRadius : AppService.effectiveCompactRadius
                color: Qt.hsva(Theme.surface.hsvHue,
                               Math.min(1, Theme.surface.hsvSaturation),
                               Math.min(1, Theme.surface.hsvValue + 0.07),
                               AppService.effectiveBgOpacity)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.13)
                border.width: 1

                // ── Barra de búsqueda ──────────────────────────────────────
                Item {
                    id: searchRow

                    height: card.pillH

                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                    }

                    // Ícono: lupa (apps), clipboard (clip mode) o smile (emoji mode)
                    Item {
                        id: searchIco
                        anchors { left: parent.left; leftMargin: 20; verticalCenter: parent.verticalCenter }
                        width: 20; height: 20

                        Image {
                            anchors.fill: parent
                            source: Theme.iconsPath + (emojiMode ? "smile.svg" : (clipMode ? "clipboard.svg" : (bangMode ? "travel-explore.svg" : "search.svg")))
                            sourceSize: Qt.size(20, 20)
                            opacity: (emojiMode || clipMode) ? 1.0 : 0.5
                            smooth: true; mipmap: false
                            layer.enabled: root._windowVisible
                            layer.effect: MultiEffect {
                                colorization: 1
                                colorizationColor: (emojiMode || clipMode) ? Theme.accent : (bangMode ? Theme.color2 : Theme.text)
                            }
                            Behavior on opacity {
                                enabled: Theme.animationsEnabled
                                 NumberAnimation { duration: 160 } }
                        }
                    }

                    Text {
                        visible: emojiMode ? searchInput.text === ";" : (clipMode ? searchInput.text === ":" : searchInput.text.length === 0)
                        text: emojiMode
                            ? I18n.t("emoji.search_placeholder", "Buscar…")
                            : (clipMode
                                ? I18n.t("launcher.clip_placeholder")
                                : (_deCount > 0 ? I18n.t("launcher.search_placeholder") + " (" + _deCount + " " + I18n.t("launcher.apps", "apps") + ")" : I18n.t("launcher.search_placeholder")))
                        color: Theme.muted
                        opacity: 0.6
                        anchors {
                            left: searchIco.right; leftMargin: 13
                            right: sendIco.left;   rightMargin: 13
                            verticalCenter: parent.verticalCenter
                        }
                        font { pixelSize: 15; family: Theme.fontFamily }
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
                        clip: true
                        color: Theme.text
                        verticalAlignment: TextInput.AlignVCenter
                        selectByMouse: true
                        focus: true
                        anchors {
                            left: searchIco.right; leftMargin: 13
                            right: sendIco.left;   rightMargin: 13
                            verticalCenter: parent.verticalCenter
                        }
                        font { pixelSize: 15; family: Theme.fontFamily }
                        CustomTextCursor {}

                        onTextChanged: {
                            if (text.startsWith(";")) {
                                emojiMode = true
                                clipMode = false
                                bangMode = false
                                currentBangMatch = null
                                calcDebounce.stop()
                                calcResult = ""
                                emojiFilterItems(text.slice(1))
                            } else if (text.startsWith(":")) {
                                clipMode = true
                                emojiMode = false
                                bangMode = false
                                currentBangMatch = null
                                calcDebounce.stop()
                                calcResult = ""
                                clipFilterItems(text.slice(1))
                            } else {
                                emojiMode = false
                                clipMode = false
                                filterApps(text)
                            }
                        }

                        Keys.onReturnPressed: {
                            if (emojiMode) { emojiLaunchSelected() }
                            else if (clipMode) { clipLaunchSelected() }
                            else if (selectedActionIndex > 0 && filteredApps.length > 0) {
                                AppService.launchAction(filteredApps[selectedIndex].id, selectedActionIndex - 1)
                                root.hide()
                            } else { launchSelected() }
                        }
                        Keys.onEnterPressed: {
                            if (emojiMode) { emojiLaunchSelected() }
                            else if (clipMode) { clipLaunchSelected() }
                            else if (selectedActionIndex > 0 && filteredApps.length > 0) {
                                AppService.launchAction(filteredApps[selectedIndex].id, selectedActionIndex - 1)
                                root.hide()
                            } else { launchSelected() }
                        }
                        Keys.onEscapePressed: root.hide()
                        Keys.onUpPressed: {
                            resultsList.registerNavKey()
                            if (emojiMode) {
                                if (emojiFilteredItems.length > 0) {
                                    emojiSelectedIndex = emojiSelectedIndex <= 0 ? emojiFilteredItems.length - 1 : emojiSelectedIndex - 1
                                    selectedActionIndex = 0
                                }
                            } else if (clipMode) {
                                if (clipFilteredItems.length > 0)
                                    clipSelectedIndex = clipSelectedIndex <= 0 ? clipFilteredItems.length - 1 : clipSelectedIndex - 1
                            } else {
                                if (filteredApps.length > 0) {
                                    selectedIndex = selectedIndex <= 0 ? filteredApps.length - 1 : selectedIndex - 1
                                    selectedActionIndex = 0
                                }
                            }
                        }
                        Keys.onDownPressed: {
                            resultsList.registerNavKey()
                            if (emojiMode) {
                                if (emojiFilteredItems.length > 0) {
                                    emojiSelectedIndex = emojiSelectedIndex >= emojiFilteredItems.length - 1 ? 0 : emojiSelectedIndex + 1
                                    selectedActionIndex = 0
                                }
                            } else if (clipMode) {
                                if (clipFilteredItems.length > 0)
                                    clipSelectedIndex = clipSelectedIndex >= clipFilteredItems.length - 1 ? 0 : clipSelectedIndex + 1
                            } else {
                                if (filteredApps.length > 0) {
                                    selectedIndex = selectedIndex >= filteredApps.length - 1 ? 0 : selectedIndex + 1
                                    selectedActionIndex = 0
                                }
                            }
                        }
                        Keys.onTabPressed: (event) => {
                            if (emojiMode && emojiData.categories && emojiData.categories.length > 0) {
                                emojiActiveCategory = (emojiActiveCategory + 1) % emojiData.categories.length
                                selectedActionIndex = 0
                                searchInput.text = ";"
                                emojiFilterItems("")
                                event.accepted = true
                            } else {
                                event.accepted = false
                            }
                        }
                        Keys.onBacktabPressed: (event) => {
                            if (emojiMode && emojiData.categories && emojiData.categories.length > 0) {
                                emojiActiveCategory = (emojiActiveCategory - 1 + emojiData.categories.length) % emojiData.categories.length
                                selectedActionIndex = 0
                                searchInput.text = ";"
                                emojiFilterItems("")
                                event.accepted = true
                            } else {
                                event.accepted = false
                            }
                        }
                        Keys.onLeftPressed: (event) => {
                            if (emojiMode) {
                                var currentItem = (emojiFilteredItems && emojiSelectedIndex >= 0 && emojiSelectedIndex < emojiFilteredItems.length) ? emojiFilteredItems[emojiSelectedIndex] : null
                                if (currentItem && currentItem.supportsSkinTone) {
                                    selectedActionIndex = selectedActionIndex <= 0 ? 5 : selectedActionIndex - 1
                                    event.accepted = true
                                    return
                                }
                            } else if (!clipMode && filteredApps.length > 0) {
                                var actCount = AppService.getActions(filteredApps[selectedIndex].id).length
                                if (actCount > 0) { selectedActionIndex = selectedActionIndex <= 0 ? actCount : selectedActionIndex - 1; event.accepted = true; return }
                            }
                            event.accepted = false
                        }
                        Keys.onRightPressed: (event) => {
                            if (emojiMode) {
                                var currentItem = (emojiFilteredItems && emojiSelectedIndex >= 0 && emojiSelectedIndex < emojiFilteredItems.length) ? emojiFilteredItems[emojiSelectedIndex] : null
                                if (currentItem && currentItem.supportsSkinTone) {
                                    selectedActionIndex = selectedActionIndex >= 5 ? 0 : selectedActionIndex + 1
                                    event.accepted = true
                                    return
                                }
                            } else if (!clipMode && filteredApps.length > 0) {
                                var actCount = AppService.getActions(filteredApps[selectedIndex].id).length
                                if (actCount > 0) { selectedActionIndex = selectedActionIndex >= actCount ? 0 : selectedActionIndex + 1; event.accepted = true; return }
                            }
                            event.accepted = false
                        }
                        Keys.onPressed: (event) => {
                            if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_1) {
                                if (clipMode) { clipDeleteSelected(); event.accepted = true }
                            } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_2) {
                                if (clipMode) { clipWipeAll(); event.accepted = true }
                            }
                        }
                    }

                    Item {
                        id: sendIco

                        width: 22
                        height: 22

                        anchors {
                            right: parent.right
                            rightMargin: 20
                            verticalCenter: parent.verticalCenter
                        }

                        Image {
                            anchors.fill: parent
                            source: Theme.iconsPath + "send.svg"
                            sourceSize: Qt.size(22, 22)
                            opacity: card.activeLen > 0 ? 1 : 0.3
                            layer.enabled: root._windowVisible
                            Behavior on opacity {
                                enabled: Theme.animationsEnabled
                                 NumberAnimation { duration: 160 } }
                            layer.effect: MultiEffect {
                                colorization: 1
                                colorizationColor: card.activeLen > 0 ? Theme.accent : Theme.muted
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: emojiMode ? emojiLaunchSelected() : (clipMode ? clipLaunchSelected() : launchSelected())
                        }

                    }

                }

                // ── Barra de categorías de emojis ──────────────────────────────
                Item {
                    id: emojiCategoryBar
                    visible: emojiMode
                    height: visible ? 42 : 0
                    anchors {
                        top: searchRow.bottom
                        left: parent.left
                        right: parent.right
                        leftMargin: 16
                        rightMargin: 16
                    }

                    Rectangle {
                        id: catPill
                        readonly property int catCount: (emojiData && emojiData.categories) ? emojiData.categories.length : 9
                        readonly property real btnWidth: catCount > 0 ? Math.floor((catRow.width - catRow.spacing * (catCount - 1)) / catCount) : 0
                        y: 4
                        x: emojiActiveCategory * (btnWidth + catRow.spacing)
                        width: btnWidth
                        height: 34
                        radius: 8
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)

                        Behavior on x {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            SpringAnimation {
                                spring: 10.8
                                damping: 0.70
                                mass: 0.90
                                epsilon: 0.85
                            }
                        }
                    }

                    Row {
                        id: catRow
                        anchors.fill: parent
                        spacing: 3

                        Repeater {
                            model: emojiData.categories

                            delegate: Rectangle {
                                required property var modelData
                                required property int index
                                readonly property bool isActive: emojiActiveCategory === index

                                width: catPill.btnWidth
                                height: 34
                                anchors.verticalCenter: parent.verticalCenter
                                radius: 8
                                color: (!isActive && catHov.hovered)
                                    ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                    : "transparent"

                                Behavior on color {
                                    enabled: Theme.animationsEnabled
                                    ColorAnimation { duration: 120 }
                                }

                                HoverHandler { id: catHov }

                                Rectangle {
                                    visible: isActive
                                    anchors {
                                        bottom: parent.bottom
                                        horizontalCenter: parent.horizontalCenter
                                        bottomMargin: 3
                                    }
                                    width: 14
                                    height: 2
                                    radius: 1
                                    color: Theme.accent
                                }

                                Image {
                                    anchors.centerIn: parent
                                    width: 18
                                    height: 18
                                    source: Theme.iconsPath + modelData.icon
                                    sourceSize: Qt.size(18, 18)
                                    layer.enabled: root._windowVisible
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: isActive ? Theme.accent : Theme.muted
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        emojiActiveCategory = index
                                        selectedActionIndex = 0
                                        searchInput.text = ";"
                                        emojiFilterItems("")
                                        searchInput.forceActiveFocus()
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    visible: emojiMode ? AppService.show_separator : (card.activeLen > 0 && AppService.show_separator)
                    opacity: (emojiMode ? AppService.show_separator : (card.activeLen > 0 && AppService.show_separator)) ? 1 : 0
                    height: 1
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                    anchors {
                        top: emojiMode ? emojiCategoryBar.bottom : searchRow.bottom
                        left: parent.left; leftMargin: 16
                        right: parent.right; rightMargin: 16
                    }
                    Behavior on opacity {
                        enabled: Theme.animationsEnabled
                        NumberAnimation { duration: 150 }
                    }
                }

                Text {
                    id: clipHintBar
                    visible: clipMode && _clipConf.showShortcutHint && card.activeLen > 0
                    anchors { top: searchRow.bottom; left: parent.left; leftMargin: 20; right: parent.right; rightMargin: 20 }
                    height: visible ? 22 : 0
                    verticalAlignment: Text.AlignVCenter
                    text: "Enter: copiar  ·  Ctrl+1: borrar  ·  Ctrl+2: wipe"
                    color: Theme.muted
                    font { pixelSize: 12; family: Theme.fontFamily }
                    elide: Text.ElideRight
                }

                Item {
                    id: resultsContainer
                    visible: card.activeLen > 0 || emojiMode
                    clip: true
                    anchors {
                        top: emojiMode ? emojiCategoryBar.bottom : ((clipMode && _clipConf.showShortcutHint) ? clipHintBar.bottom : searchRow.bottom)
                        topMargin: emojiMode ? 6 : 8
                        left: parent.left;   leftMargin:   8
                        right: parent.right; rightMargin:  8
                        bottom: parent.bottom; bottomMargin: 8
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: emojiMode && emojiFilteredItems.length === 0
                        text: !emojiMode ? "" : ((emojiActiveCategory === 0 && searchInput.text.trim() === ";")
                            ? I18n.t("emoji.empty.no_recents", "No hay emojis recientes")
                            : I18n.t("emoji.empty.no_results", "Sin resultados").replace("%1", searchInput.text.slice(1).trim()))
                        color: Theme.muted
                        font { pixelSize: 14; family: Theme.fontFamily }
                    }

                    Rectangle {
                        id: hlRect
                        readonly property int curIdx: resultsList.currentIndex
                        readonly property real rowH: clipMode ? clipRowH : card.itemH
                        readonly property real itemTop: curIdx >= 0 ? curIdx * rowH : 0
                        readonly property real targetH: rowH
                        readonly property real maxTargetY: Math.max(0, resultsContainer.height - targetH)
                        readonly property real targetY: Math.max(0, Math.min(maxTargetY, itemTop - resultsList.targetContentY))
                        readonly property real targetW: resultsList.width - launcherSb.reservedSpace

                        readonly property real distY: Math.abs(targetY - y)
                        readonly property real maxAnimatedDist: rowH * 8
                        readonly property bool isInstantJump: distY > maxAnimatedDist || resultsList._isWrapJump
                        readonly property real effectiveSpring: 8.5 + Math.min(1.0, (distY || 0) / 320) * 2.5
                        readonly property real effectiveDamping: 0.65 + Math.min(1.0, (distY || 0) / 320) * 0.08
                        readonly property bool isAtBottom: resultsList.count > 0 && curIdx >= 0 && (targetY + targetH >= Math.floor(resultsContainer.height - 4))
                        readonly property real baseRadius: AppService.effectiveHighlightRadius
                        readonly property real targetBottomRadius: (isAtBottom && baseRadius < AppService.effectiveExpandedRadius)
                            ? AppService.effectiveExpandedRadius
                            : baseRadius
                        property real currentBottomRadius: targetBottomRadius

                        y: targetY
                        width: targetW
                        height: targetH
                        topLeftRadius: baseRadius
                        topRightRadius: baseRadius
                        bottomLeftRadius: currentBottomRadius
                        bottomRightRadius: currentBottomRadius
                        color: Qt.hsva(Theme.accent.hsvHue, Math.min(1, Theme.accent.hsvSaturation), Math.min(1, Theme.accent.hsvValue), 0.18)
                        visible: resultsList.count > 0 && curIdx >= 0

                        Behavior on y {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !resultsList._modelResetting && !hlRect.isInstantJump && !cardHeightAnim.running
                            SpringAnimation {
                                spring: (hlRect.effectiveSpring !== undefined && !isNaN(hlRect.effectiveSpring)) ? hlRect.effectiveSpring : 8.5
                                damping: (hlRect.effectiveDamping !== undefined && !isNaN(hlRect.effectiveDamping)) ? hlRect.effectiveDamping : 0.65
                                mass: 0.75
                                epsilon: 0.50
                            }
                        }
                        Behavior on height {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !resultsList._modelResetting && !hlRect.isInstantJump && !cardHeightAnim.running
                            SpringAnimation {
                                spring: 8.5
                                damping: 0.65
                                mass: 0.75
                                epsilon: 0.50
                            }
                        }
                        Behavior on width {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !resultsList._modelResetting && !hlRect.isInstantJump && !cardHeightAnim.running
                            SpringAnimation {
                                spring: 8.5
                                damping: 0.65
                                mass: 0.75
                                epsilon: 0.50
                            }
                        }
                        Behavior on currentBottomRadius {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !resultsList._modelResetting && !hlRect.isInstantJump && !cardHeightAnim.running
                            SpringAnimation {
                                spring: 12.0
                                damping: 0.70
                                mass: 0.60
                                epsilon: 0.25
                            }
                        }

                        Rectangle {
                            visible: AppService.show_highlight_indicator
                            width: 3
                            height: 22
                            radius: Math.min(2, AppService.effectiveHighlightRadius)
                            color: Theme.accent
                            anchors {
                                left: parent.left
                                leftMargin: Math.round(3 + Math.max(0, AppService.effectiveHighlightRadius - 6) * 0.25)
                                verticalCenter: parent.verticalCenter
                            }
                        }
                    }

                    ListView {
                        id: resultsList
                        anchors.fill: parent
                        clip: false
                        reuseItems: true
                        model: clipMode ? clipFilteredItems : (emojiMode ? emojiFilteredItems : filteredApps)
                        currentIndex: clipMode ? clipSelectedIndex : (emojiMode ? emojiSelectedIndex : selectedIndex)
                        interactive: false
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
                                if (emojiMode) {
                                    if (emojiSelectedIndex !== idx) {
                                        emojiSelectedIndex = idx
                                        selectedActionIndex = 0
                                    }
                                } else if (clipMode) {
                                    clipSelectedIndex = idx
                                    clipHoveredIndex = idx
                                } else {
                                    selectedIndex = idx
                                    selectedActionIndex = 0
                                }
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

                        function getItemIndexAt(absY) {
                            if (count <= 0) return -1
                            const rowH = clipMode ? clipRowH : card.itemH
                            return Math.max(0, Math.min(count - 1, Math.floor(absY / rowH)))
                        }

                        function ensureIndexVisible(idx, immediate) {
                            if (count <= 0 || idx < 0) {
                                targetContentY = 0
                                if (immediate) contentY = 0
                                return
                            }
                            const rowH = clipMode ? clipRowH : card.itemH
                            const itemTop = idx * rowH
                            const itemBottom = itemTop + rowH
                            const viewH = resultsList.height
                            const maxScroll = Math.max(0, count * rowH - viewH)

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
                    MouseArea {
                        anchors.fill: parent
                        propagateComposedEvents: true
                        onWheel: (wheel) => {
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
                                const rowH = clipMode ? clipRowH : card.itemH
                                const maxScroll = Math.max(0, resultsList.count * rowH - resultsList.height)
                                const curIdx = emojiMode ? emojiSelectedIndex : (clipMode ? clipSelectedIndex : selectedIndex)

                                const cursorY = Math.max(0, Math.min(resultsList.height - 1, wheel.y))
                                var pt = resultsList.mapToItem(null, wheel.x, wheel.y)
                                resultsList.lastGlobalX = pt.x
                                resultsList.lastGlobalY = pt.y
                                resultsList.mouseNavActive = true

                                if (maxScroll > 0) {
                                    const steps = Math.max(1, Math.round(Math.abs(wheel.angleDelta.y) / 120))
                                    const scrollDelta = steps * rowH

                                    if (wheel.angleDelta.y < 0) {
                                        const oldTarget = resultsList.targetContentY
                                        const newTarget = Math.min(maxScroll, oldTarget + scrollDelta)
                                        if (newTarget !== oldTarget) {
                                            resultsList.targetContentY = newTarget
                                            resultsList.contentY = newTarget
                                            const newIdx = resultsList.getItemIndexAt(newTarget + cursorY)
                                            if (emojiMode) {
                                                emojiSelectedIndex = newIdx
                                                selectedActionIndex = 0
                                            } else if (clipMode) {
                                                clipSelectedIndex = newIdx
                                                clipHoveredIndex = newIdx
                                            } else {
                                                selectedIndex = newIdx
                                                selectedActionIndex = 0
                                            }
                                        } else {
                                            const nextIdx = Math.min(resultsList.count - 1, curIdx + 1)
                                            if (emojiMode) {
                                                emojiSelectedIndex = nextIdx
                                                selectedActionIndex = 0
                                            } else if (clipMode) {
                                                clipSelectedIndex = nextIdx
                                                clipHoveredIndex = nextIdx
                                            } else {
                                                selectedIndex = nextIdx
                                                selectedActionIndex = 0
                                            }
                                        }
                                    } else {
                                        const oldTarget = resultsList.targetContentY
                                        const newTarget = Math.max(0, oldTarget - scrollDelta)
                                        if (newTarget !== oldTarget) {
                                            resultsList.targetContentY = newTarget
                                            resultsList.contentY = newTarget
                                            const newIdx = resultsList.getItemIndexAt(newTarget + cursorY)
                                            if (emojiMode) {
                                                emojiSelectedIndex = newIdx
                                                selectedActionIndex = 0
                                            } else if (clipMode) {
                                                clipSelectedIndex = newIdx
                                                clipHoveredIndex = newIdx
                                            } else {
                                                selectedIndex = newIdx
                                                selectedActionIndex = 0
                                            }
                                        } else {
                                            const prevIdx = Math.max(0, curIdx - 1)
                                            if (emojiMode) {
                                                emojiSelectedIndex = prevIdx
                                                selectedActionIndex = 0
                                            } else if (clipMode) {
                                                clipSelectedIndex = prevIdx
                                                clipHoveredIndex = prevIdx
                                            } else {
                                                selectedIndex = prevIdx
                                                selectedActionIndex = 0
                                            }
                                        }
                                    }
                                } else {
                                    if (wheel.angleDelta.y < 0) {
                                        const nextIdx = curIdx >= resultsList.count - 1 ? 0 : curIdx + 1
                                        if (emojiMode) {
                                            emojiSelectedIndex = nextIdx
                                            selectedActionIndex = 0
                                        } else if (clipMode) {
                                            clipSelectedIndex = nextIdx
                                            clipHoveredIndex = nextIdx
                                        } else {
                                            selectedIndex = nextIdx
                                            selectedActionIndex = 0
                                        }
                                    } else {
                                        const prevIdx = curIdx <= 0 ? resultsList.count - 1 : curIdx - 1
                                        if (emojiMode) {
                                            emojiSelectedIndex = prevIdx
                                            selectedActionIndex = 0
                                        } else if (clipMode) {
                                            clipSelectedIndex = prevIdx
                                            clipHoveredIndex = prevIdx
                                        } else {
                                            selectedIndex = prevIdx
                                            selectedActionIndex = 0
                                        }
                                    }
                                }
                            } else if (wheel.angleDelta.x !== 0) {
                                if (emojiMode) {
                                    var currentItem = (emojiFilteredItems && emojiSelectedIndex >= 0 && emojiSelectedIndex < emojiFilteredItems.length) ? emojiFilteredItems[emojiSelectedIndex] : null
                                    if (currentItem && currentItem.supportsSkinTone) {
                                        if (wheel.angleDelta.x < 0) {
                                            selectedActionIndex = selectedActionIndex >= 5 ? 0 : selectedActionIndex + 1
                                        } else {
                                            selectedActionIndex = selectedActionIndex <= 0 ? 5 : selectedActionIndex - 1
                                        }
                                    }
                                } else if (!clipMode && filteredApps.length > 0) {
                                    var app = filteredApps[selectedIndex]
                                    if (app && app.id) {
                                        var actCount = AppService.getActions(app.id).length
                                        if (actCount > 0) {
                                            if (wheel.angleDelta.x < 0) {
                                                selectedActionIndex = selectedActionIndex >= actCount ? 0 : selectedActionIndex + 1
                                            } else {
                                                selectedActionIndex = selectedActionIndex <= 0 ? actCount : selectedActionIndex - 1
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        onClicked: (mouse) => { return mouse.accepted = false }
                    }
                    ScrollBar.vertical: CustomScrollBar {
                        id: launcherSb
                        thickness: 3
                        gap: 3
                        thumbOpacity: 0.65
                        interactive: false
                        suppressed: !root._scrollbarReady
                    }

                    delegate: Rectangle {
                        id: rowDelegate
                        required property var modelData
                        required property int index
                        readonly property int rowIndex: index
                        readonly property bool isSel: emojiMode ? (index === emojiSelectedIndex) : (clipMode ? (index === clipSelectedIndex) : (index === selectedIndex))
                        readonly property bool isLastItem: index === resultsList.count - 1
                        width: resultsList.width - launcherSb.reservedSpace
                        height: clipMode ? clipRowH : card.itemH
                        topLeftRadius: AppService.effectiveHighlightRadius
                        topRightRadius: AppService.effectiveHighlightRadius
                        bottomLeftRadius: (isLastItem && AppService.effectiveHighlightRadius < AppService.effectiveExpandedRadius)
                            ? AppService.effectiveExpandedRadius
                            : AppService.effectiveHighlightRadius
                        bottomRightRadius: (isLastItem && AppService.effectiveHighlightRadius < AppService.effectiveExpandedRadius)
                            ? AppService.effectiveExpandedRadius
                            : AppService.effectiveHighlightRadius
                        color: (!isSel && resultsList.mouseNavActive && rowHov.containsMouse) ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07) : "transparent"
                        Behavior on color {
                            enabled: Theme.animationsEnabled
                             ColorAnimation { duration: 100 } }
                        HoverHandler {
                            id: rowHov
                            onHoveredChanged: {
                                if (clipMode) {
                                    if (rowHov.hovered) clipHoveredIndex = index
                                    else if (clipHoveredIndex === index) clipHoveredIndex = -1
                                }
                            }
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            hoverEnabled: true
                            onPositionChanged: (mouse) => resultsList.handleItemHover(index, mouse, this)
                            onExited: {
                                if (clipMode && clipHoveredIndex === index) clipHoveredIndex = -1
                            }
                            onClicked: {
                                if (emojiMode) {
                                    selectedActionIndex = 0
                                    emojiSelectedIndex = index
                                    emojiLaunchSelected()
                                }
                                else if (clipMode) { clipSelectedIndex = index; clipLaunchSelected() }
                                else { selectedIndex = index; launchSelected() }
                            }
                        }
                        Item {
                            visible: clipMode
                            anchors.fill: parent
                            Text {
                                visible: modelData.isImage === true
                                anchors { left: parent.left; leftMargin: 16; right: clipDelBtn.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                text: "[IMAGEN  ·  " + formatImageMeta(modelData.meta || "") + "]"
                                color: Theme.accent; font { pixelSize: 13; family: Theme.fontFamily; italic: true }
                                elide: Text.ElideRight; opacity: isSel ? 1.0 : 0.80
                            }
                            Item {
                                id: clipTextClipItem
                                visible: modelData.isImage !== true
                                clip: true
                                anchors { left: parent.left; leftMargin: 16; right: clipDelBtn.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
                                height: clipTextA.implicitHeight

                                readonly property bool overflows: clipTextA.implicitWidth > clipTextClipItem.width
                                readonly property real gap: 32
                                readonly property real stride: clipTextA.implicitWidth + gap
                                property real offset: 0

                                SequentialAnimation on offset {
                                    running: clipTextClipItem.overflows && isSel && Theme.animationsEnabled && root._windowVisible
                                    loops: Animation.Infinite
                                    PauseAnimation { duration: 1500 }
                                    NumberAnimation {
                                        from: 0; to: -clipTextClipItem.stride
                                        duration: clipTextClipItem.stride * 12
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
                                    id: clipTextA
                                    x: clipTextClipItem.offset
                                    text: modelData.display || ""
                                    textFormat: Text.PlainText
                                    color: isSel ? Theme.accent : Theme.text
                                    font { pixelSize: 14; family: Theme.fontFamily }
                                    elide: (clipTextClipItem.overflows && isSel) ? Text.ElideNone : Text.ElideRight
                                    width: (clipTextClipItem.overflows && isSel) ? undefined : parent.width

                                    Behavior on color {
                                        enabled: Theme.animationsEnabled
                                        ColorAnimation { duration: 100 }
                                    }
                                }

                                Text {
                                    x: clipTextClipItem.offset + clipTextClipItem.stride
                                    visible: clipTextClipItem.overflows && isSel
                                    text: clipTextA.text
                                    color: clipTextA.color
                                    font: clipTextA.font
                                }
                            }
                            Item {
                                id: clipDelBtn; z: 1
                                anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                                width: 22; height: 22
                                HoverHandler { id: delHov }
                                Image {
                                    anchors.fill: parent; source: Theme.iconsPath + "delete.svg"; sourceSize: Qt.size(22,22)
                                    opacity: (isSel || delHov.hovered) ? 1.0 : 0.30
                                    Behavior on opacity {
                                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                        NumberAnimation { duration: 160 }
                                    }
                                    layer.enabled: root._windowVisible && clipMode && !GamemodeService.gamemodeActive
                                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: (isSel || delHov.hovered) ? Theme.accent : Theme.muted }
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: { clipSelectedIndex = index; clipDeleteSelected() }
                                }
                            }
                        }
                        RowLayout {
                            visible: !clipMode
                            spacing: 12

                            anchors {
                                fill: parent
                                leftMargin: 14
                                rightMargin: 14
                            }

                            ClippingRectangle {
                                visible: !modelData.isCalc && !modelData.isBang && !modelData.isEmoji
                                width: 28
                                height: 28
                                radius: GeneralConfig.iconRadius * width / 200
                                color: "transparent"

                                Image {
                                    id: appIco

                                    anchors.fill: parent
                                    asynchronous: true
                                    cache: true
                                    smooth: true
                                    mipmap: false
                                    fillMode: Image.PreserveAspectFit
                                    sourceSize: Qt.size(64, 64)
                                    source: resolveAppIcon(modelData)
                                    visible: status === Image.Ready && paintedWidth > 0
                                }

                                Rectangle {
                                    // fallback: sin source, nulo, o error
                                    visible: appIco.source === "" || appIco.status === Image.Null || appIco.status === Image.Error || (appIco.status === Image.Ready && appIco.paintedWidth === 0)
                                    anchors.fill: parent
                                    radius: GeneralConfig.iconRadius * width / 200
                                    color: Qt.hsva(Theme.accent.hsvHue, Math.min(1, Theme.accent.hsvSaturation * 0.55), Math.min(1, Theme.accent.hsvValue), 0.24)

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.name ? modelData.name.charAt(0).toUpperCase() : "?"
                                        color: Theme.accent

                                        font {
                                            pixelSize: 13
                                            bold: true
                                            family: Theme.fontFamily
                                        }

                                    }

                                }

                            }

                            // ── Ícono de Emoji ──────────────────────────────────────────────────
                            Item {
                                visible: modelData.isEmoji === true
                                width: 28
                                height: 28
                                Layout.alignment: Qt.AlignVCenter

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.emoji || ""
                                    font.pixelSize: 22
                                }
                            }

                            // ── Ícono de Bang (favicon cacheado) ─────────────────────────────────
                            ClippingRectangle {
                                id: bangIcoItem
                                visible: (modelData.isBang || false) && !modelData.isEmoji
                                width: 28
                                height: 28
                                radius: GeneralConfig.iconRadius * width / 200
                                color: "transparent"

                                // El source sólo se actualiza cuando el prefijo o la versión cambia
                                readonly property string _stableSource: {
                                    if (!modelData.isBang || !modelData.bangIconPath) return ""
                                    return "file://" + modelData.bangIconPath + "?v=" + AppService.faviconVersion
                                }

                                Image {
                                    id: bangIco
                                    anchors.fill: parent
                                    asynchronous: true
                                    cache: true
                                    smooth: true
                                    fillMode: Image.PreserveAspectCrop
                                    sourceSize: Qt.size(28, 28)
                                    source: bangIcoItem._stableSource
                                    visible: status === Image.Ready && paintedWidth > 0
                                }

                                Rectangle {
                                    visible: !bangIco.visible
                                    anchors.fill: parent
                                    radius: GeneralConfig.iconRadius * width / 200
                                    color: Qt.hsva(Theme.accent.hsvHue, Math.min(1, Theme.accent.hsvSaturation * 0.55), Math.min(1, Theme.accent.hsvValue), 0.24)

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.bangData ? modelData.bangData.bang.name.charAt(0).toUpperCase() : "B"
                                        color: Theme.accent
                                        font { pixelSize: 13; bold: true; family: Theme.fontFamily }
                                    }
                                }
                            }

                            Image {
                                visible: (modelData.isCalc || false) && !modelData.isEmoji
                                width: 28
                                height: 28
                                source: Theme.iconsPath + "calculate.svg"
                                sourceSize: Qt.size(28, 28)
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                                mipmap: false
                                layer.enabled: root._windowVisible

                                layer.effect: MultiEffect {
                                    colorization: 1
                                    colorizationColor: Theme.accent
                                }

                            }

                            Item {
                                id: appTextClipItem
                                clip: true
                                Layout.fillWidth: true
                                height: appTextA.implicitHeight

                                readonly property bool overflows: appTextA.implicitWidth > appTextClipItem.width
                                readonly property real gap: 32
                                readonly property real stride: appTextA.implicitWidth + gap
                                property real offset: 0

                                SequentialAnimation on offset {
                                    running: appTextClipItem.overflows && isSel && Theme.animationsEnabled && root._windowVisible
                                    loops: Animation.Infinite
                                    PauseAnimation { duration: 1500 }
                                    NumberAnimation {
                                        from: 0; to: -appTextClipItem.stride
                                        duration: appTextClipItem.stride * 12
                                        easing.type: Easing.Linear
                                    }
                                }

                                readonly property bool isSelected: isSel
                                onIsSelectedChanged: {
                                    if (!isSelected) offset = 0
                                }
                                onWidthChanged: offset = 0
                                onOverflowsChanged: offset = 0

                                Text {
                                    id: appTextA
                                    x: appTextClipItem.offset
                                    text: modelData.name || ""
                                    textFormat: Text.PlainText
                                    color: isSel ? (modelData.isCalc ? Theme.color2 : Theme.accent) : Theme.text
                                    elide: (appTextClipItem.overflows && isSel) ? Text.ElideNone : Text.ElideRight
                                    width: (appTextClipItem.overflows && isSel) ? undefined : parent.width

                                    font {
                                        pixelSize: 14
                                        family: Theme.fontFamily
                                    }

                                    Behavior on color {
                                        enabled: Theme.animationsEnabled
                                        ColorAnimation { duration: 100 }
                                    }
                                }

                                Text {
                                    x: appTextClipItem.offset + appTextClipItem.stride
                                    visible: appTextClipItem.overflows && isSel
                                    text: appTextA.text
                                    color: appTextA.color
                                    font: appTextA.font
                                }
                            }

                            Row {
                                visible: !!modelData && !modelData.isCalc && !modelData.isBang && !modelData.isEmoji
                                spacing: 8
                                Layout.alignment: Qt.AlignVCenter

                                Repeater {
                                    model: (modelData && modelData.id) ? AppService.getActions(modelData.id) : []
                                    delegate: Rectangle {
                                        id: actionBtn
                                        readonly property bool isFocused: isSel && selectedActionIndex === (index + 1)
                                        readonly property bool isActive: actionHov.hovered || isFocused

                                        height: 24
                                        width: isActive ? Math.min(220, 24 + actionNameText.implicitWidth + 14) : 24
                                        radius: Math.min(12, AppService.effectiveHighlightRadius)
                                        color: isActive ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                                        clip: true

                                        Behavior on width {
                                            enabled: Theme.animationsEnabled
                                            SpringAnimation {
                                                spring: 6.5
                                                damping: 0.65
                                                mass: 0.50
                                                epsilon: 0.25
                                            }
                                        }
                                        Behavior on color {
                                            enabled: Theme.animationsEnabled
                                            ColorAnimation { duration: 150 }
                                        }

                                        HoverHandler { id: actionHov }

                                        Row {
                                            id: actionContent
                                            anchors {
                                                left: parent.left
                                                leftMargin: 5
                                                verticalCenter: parent.verticalCenter
                                            }
                                            spacing: 6

                                            Item {
                                                width: 14; height: 14
                                                anchors.verticalCenter: parent.verticalCenter

                                                Image {
                                                    anchors.fill: parent
                                                    source: Theme.iconsPath + "play.svg"
                                                    sourceSize: Qt.size(14, 14)
                                                    opacity: actionBtn.isActive ? 1.0 : 0.65
                                                    Behavior on opacity {
                                                        enabled: Theme.animationsEnabled
                                                        NumberAnimation { duration: 150 }
                                                    }
                                                    layer.enabled: root._windowVisible
                                                    layer.effect: MultiEffect {
                                                        colorization: 1.0
                                                        colorizationColor: actionBtn.isActive ? Theme.accent : Theme.text
                                                    }
                                                }

                                                Text {
                                                    anchors.bottom: parent.bottom
                                                    anchors.right: parent.right
                                                    anchors.bottomMargin: -4
                                                    anchors.rightMargin: -1
                                                    text: (index + 1).toString()
                                                    font { pixelSize: 9; bold: true; family: Theme.fontFamily }
                                                    color: actionBtn.isActive ? Theme.accent : Theme.text
                                                    Behavior on color {
                                                        enabled: Theme.animationsEnabled
                                                        ColorAnimation { duration: 150 }
                                                    }
                                                }
                                            }

                                            Text {
                                                id: actionNameText
                                                visible: actionBtn.width > 28
                                                opacity: Math.max(0.0, Math.min(1.0, (actionBtn.width - 24) / 36))
                                                text: modelData.name || ""
                                                color: Theme.accent
                                                font { pixelSize: 12; family: Theme.fontFamily; bold: true }
                                                elide: Text.ElideRight
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                AppService.launchAction(appData.id, index);
                                                root.hide();
                                            }
                                        }
                                    }
                                }
                            }

                            Row {
                                visible: !!modelData && modelData.isEmoji === true && modelData.supportsSkinTone === true
                                spacing: 6
                                Layout.alignment: Qt.AlignVCenter

                                Repeater {
                                    model: emojiData ? emojiData.skinToneModifiers : []
                                    delegate: Rectangle {
                                        id: skinBtn
                                        required property var modelData
                                        required property int index
                                        readonly property string variantEmoji: (emojiData && rowDelegate.modelData && rowDelegate.modelData.emoji)
                                            ? emojiData.applySkinTone(rowDelegate.modelData.emoji, modelData)
                                            : ""
                                        readonly property string skinName: (root.skinToneNames && index < root.skinToneNames.length) ? root.skinToneNames[index] : ""
                                        readonly property bool isFocused: rowDelegate.isSel && selectedActionIndex === (index + 1)
                                        readonly property bool isActive: skinHov.hovered || isFocused

                                        height: 24
                                        width: isActive ? Math.min(160, 26 + skinNameText.implicitWidth + 14) : 26
                                        radius: Math.min(12, AppService.effectiveHighlightRadius)
                                        color: isActive
                                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                                            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                                        clip: true

                                        Behavior on width {
                                            enabled: Theme.animationsEnabled
                                            SpringAnimation {
                                                spring: 6.5
                                                damping: 0.65
                                                mass: 0.50
                                                epsilon: 0.25
                                            }
                                        }
                                        Behavior on color {
                                            enabled: Theme.animationsEnabled
                                             ColorAnimation { duration: 150 }
                                        }

                                        HoverHandler { id: skinHov }

                                        Row {
                                            id: skinContent
                                            anchors {
                                                left: parent.left
                                                leftMargin: 4
                                                verticalCenter: parent.verticalCenter
                                            }
                                            spacing: 4

                                            Item {
                                                width: 18
                                                height: 18
                                                anchors.verticalCenter: parent.verticalCenter

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: skinBtn.variantEmoji
                                                    font.pixelSize: 13
                                                }
                                            }

                                            Text {
                                                id: skinNameText
                                                visible: skinBtn.width > 28
                                                opacity: Math.max(0.0, Math.min(1.0, (skinBtn.width - 26) / 30))
                                                text: skinBtn.skinName
                                                color: Theme.accent
                                                font { pixelSize: 11; family: Theme.fontFamily; bold: true }
                                                elide: Text.ElideRight
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                emojiSelectedIndex = rowDelegate.rowIndex
                                                emojiLaunchSelected(skinBtn.variantEmoji)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                    }

                }

                }

                Behavior on height {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    SpringAnimation {
                        id: cardHeightAnim
                        spring:  10.00
                        damping: 0.65
                        mass:    1.00
                        epsilon: 2.00
                        onRunningChanged: {
                            if (!running && !scrollbarCooldownTimer.running) {
                                root._scrollbarReady = true;
                            }
                        }
                    }
                }

                Behavior on radius {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    SpringAnimation {
                        spring:  10.00
                        damping: 0.65
                        mass:    1.00
                        epsilon: 2.00
                    }
                }

            }

        }

        // ── Preview de imagen (solo modo clipboard) ────────────────────────────────
        Rectangle {
            id: previewPopup
            readonly property int   prevW: _clipConf.previewWidth
            readonly property int   prevH: _clipConf.previewHeight
            readonly property string pos:  _clipConf.previewPosition
            property bool _ready: false

            Timer {
                id: clipCooldownTimer
                interval: 1000
                repeat: false
                onTriggered: previewPopup._ready = true
            }

            Connections {
                target: root
                function onClipModeChanged() {
                    if (root.clipMode) {
                        previewPopup._ready = false
                        clipCooldownTimer.restart()
                    } else {
                        clipCooldownTimer.stop()
                        previewPopup._ready = false
                    }
                }
            }

            width:  prevW
            height: prevH
            radius: 14
            x: {
                switch (pos) {
                    case "left":   return Math.max(8, pill.x - prevW - 16)
                    case "top":
                    case "bottom": return pill.x + (pill.width - prevW) / 2
                    default:       return Math.min(win.width - prevW - 8, pill.x + pill.width + 16)
                }
            }
            y: {
                switch (pos) {
                    case "top":    return Math.max(8, pill.y - prevH - 16)
                    case "bottom": return Math.min(win.height - prevH - 8, pill.y + card.height + 16)
                    default:       return Math.max(8, Math.min(win.height - prevH - 8, pill.y + card.height/2 - prevH/2))
                }
            }
            Behavior on x {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                SpringAnimation {
                    spring: 8.0
                    damping: 0.88
                    mass: 0.50
                    epsilon: 0.5
                }
            }
            Behavior on y {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                SpringAnimation {
                    spring: 8.0
                    damping: 0.88
                    mass: 0.50
                    epsilon: 0.5
                }
            }
            visible: opacity > 0.001
            opacity: _ready && clipMode && activePreviewSource !== "" ? 1.0 : 0.0
            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
            }
            color: Qt.hsva(Theme.surface.hsvHue,
                           Math.min(1, Theme.surface.hsvSaturation),
                           Math.min(1, Theme.surface.hsvValue + 0.07),
                           Math.min(1.0, AppService.effectiveBgOpacity + 0.15))
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
            border.width: 1
            layer.enabled: root._windowVisible && clipMode && activePreviewSource !== "" && opacity > 0.001 && !GamemodeService.gamemodeActive
            layer.effect: MultiEffect {
                shadowEnabled: false; shadowColor: "#C0000000"
                shadowBlur: 0.75; shadowVerticalOffset: 10; shadowHorizontalOffset: 0
            }
            Image {
                anchors.fill: parent; anchors.margins: 10
                source: clipMode && activePreviewSource !== "" ? activePreviewSource : ""
                fillMode: Image.PreserveAspectFit
                smooth: true; mipmap: false; asynchronous: true
                cache: false
                sourceSize: width > 0 && height > 0 ? Qt.size(width, height) : Qt.size(prevW, prevH)
            }
        }

    }


    ContextMenu {
        id: sharedContextMenu
    }

    Component.onDestruction: {
        if (qalcProc.running)        qalcProc.running        = false
        if (wlCopyProc.running)      wlCopyProc.running      = false
        if (lockCheck.running)       lockCheck.running       = false
        if (lockWatcher.running)     lockWatcher.running     = false
        if (clipListProc.running)    clipListProc.running    = false
        if (clipPreviewDecoder.running) clipPreviewDecoder.running = false
    }
}
