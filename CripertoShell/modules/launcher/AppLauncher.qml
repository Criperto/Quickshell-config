// AppLauncher.qml ─── Lanzador de aplicaciones (componente embebido)
// Refactor:
//   Antes: ShellRoot independiente, lanzado con `qs -p`. Cada apertura iniciaba
//   un proceso qs nuevo + cargaba caché → ~300-500ms de delay.
//   Ahora: Scope embebido en shell.qml. Caché y procesos auxiliares se cargan
//   1× al arranque del shell. Apertura es instantánea (toggle de visible).
// Trigger: qs ipc call panel launcher (definido en shell.qml)
// Controles:
// Escribir Buscar apps
// ↑ / ↓ o Scroll Navegar resultados
// Enter / send Lanzar app seleccionada
// Clic en ítem Lanzar esa app
// Escape / clic fuera Cerrar (oculta, no destruye)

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

    property var sharedShell: null
    readonly property string ownerId: "app"
    readonly property var shell: root.sharedShell ? root.sharedShell : localShellLoader.item
    readonly property bool _ownsShell: Boolean(root.shell && root.shell.activeOwnerId === root.ownerId)
    property bool _sessionOpen: false
    property int  _lockEpoch: 0
    property real _bodyOpacity: 1.0
    property bool _fadingOut: false

    Behavior on _bodyOpacity {
        id: bodyFadeAnim
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 150 }
    }

    Loader {
        id: localShellLoader
        active: !root.sharedShell
        sourceComponent: LauncherCardShell {
            layerNamespace: AppService.effectiveBgOpacity < 0.50 ? "qsf-app-launcher" : "qs-app-launcher"
        }
    }

    // Soporte Multi-Monitor Dinámico y ciclo de vida delegado en LauncherCardShell
    readonly property bool active: Boolean(root.shell && root.shell.active && root._ownsShell)
    readonly property bool _windowVisible: Boolean(root.shell && root.shell.windowVisible && (root._ownsShell || root._fadingOut))
    readonly property ShellScreen targetScreen: root.shell ? root.shell.targetScreen : null
    readonly property real monitorOpacity: root.shell ? root.shell.monitorOpacity : 1.0

    function resolveFocusedScreen(): ShellScreen {
        return shell ? shell.resolveFocusedScreen() : null;
    }

    function isDifferentMonitor(focused: ShellScreen): bool {
        return shell ? shell.isDifferentMonitor(focused) : false;
    }

    function migrateToMonitor(screen: ShellScreen) {
        if (shell) shell.migrateToMonitor(screen);
    }

    function forceHideImmediate() {
        if (shell && root._ownsShell) shell.forceHideImmediate();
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
        return shell.cleanText(str, true);
    }

    // ── Lockfiles para exclusión mutua con fallback standalone ────────────────
    readonly property string _xdgDir: Quickshell.env("XDG_RUNTIME_DIR") || "/dev/shm"
    readonly property string lockFile: _xdgDir + "/qs-app-launcher.lock"
    readonly property string otherLockFile: _xdgDir + "/qs-custom-launcher.lock"

    readonly property bool effectiveHighContrast: shell.effectiveHighContrast

    function selectionFgColor(baseColor) {
        return shell.selectionFgColor(baseColor);
    }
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
    property bool _clipPreviewDirty: false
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
        if (typeof DependencyService !== "undefined") {
            if (cmd.indexOf("cliphist") !== -1 && !DependencyService.require("cliphist", "Clipboard"))
                return
            if (cmd.indexOf("wl-copy") !== -1 && !DependencyService.require("wl-copy", "Clipboard"))
                return
        }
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
    property var  _emojiSearchIndex:   []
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

    Timer {
        id: emojiUnloadTimer
        interval: 1500
        repeat: false
        onTriggered: {
            if (!root.emojiMode) {
                root._emojiSearchIndex = []
                I18n.unloadEmojiData()
            }
        }
    }

    Loader {
        id: emojiDataLoader
        active: root.emojiMode
        sourceComponent: EmojiData {}
        onLoaded: {
            root._rebuildEmojiIndex()
            if (root.emojiMode && shell) {
                root.emojiFilterItems(shell.searchInput.text.startsWith(";") ? shell.searchInput.text.slice(1) : "")
            }
        }
    }

    onEmojiModeChanged: {
        if (emojiMode) {
            emojiUnloadTimer.stop()
            I18n.ensureEmojiLoaded()
            emojiRecentFileView.reload()
            if (emojiDataLoader.item && root._emojiSearchIndex.length === 0) {
                root._rebuildEmojiIndex()
            }
            emojiSelectedIndex = 0
            selectedActionIndex = 0
            emojiFilterItems(shell.searchInput.text.startsWith(";") ? shell.searchInput.text.slice(1) : "")
        } else {
            emojiUnloadTimer.restart()
        }
    }

    Connections {
        target: I18n
        enabled: root.emojiMode
        function on_AEmojiChanged() {
            if (!root.emojiMode) return
            root._rebuildEmojiIndex()
            emojiRecentFileView.reload()
            emojiFilterItems(shell.searchInput.text.startsWith(";") ? shell.searchInput.text.slice(1) : "")
        }
        function on_FEmojiChanged() {
            if (!root.emojiMode) return
            root._rebuildEmojiIndex()
            emojiRecentFileView.reload()
            emojiFilterItems(shell.searchInput.text.startsWith(";") ? shell.searchInput.text.slice(1) : "")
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
            supportsSkinTone: (emojiDataLoader.item && emojiDataLoader.item.supportsSkinTone) ? emojiDataLoader.item.supportsSkinTone(cleanCh) : false
        }
    }

    function _rebuildEmojiIndex() {
        var ed = emojiDataLoader.item
        if (!ed || !ed.emojiByCategory) {
            root._emojiSearchIndex = []
            return
        }
        var activeItems = (I18n.strings && I18n.strings.emoji && I18n.strings.emoji.items) ? I18n.strings.emoji.items : {}
        var enItems = (I18n.stringsFallback && I18n.stringsFallback.emoji && I18n.stringsFallback.emoji.items) ? I18n.stringsFallback.emoji.items : {}
        var catKeys = ["smileys","animals","food","activities","travel","objects","symbols","flags"]
        var idx = []
        for (var c = 0; c < catKeys.length; c++) {
            var emList = ed.emojiByCategory[catKeys[c]] || []
            for (var i = 0; i < emList.length; i++) {
                var ch = emList[i]
                var entry = activeItems[ch] || enItems[ch] || {}
                var trRaw = entry.name || (enItems[ch] ? enItems[ch].name : "") || ""
                var origRaw = entry.orig || (enItems[ch] ? enItems[ch].orig : "") || ""
                var kwsRaw = Array.isArray(entry.kw) ? entry.kw : (enItems[ch] && Array.isArray(enItems[ch].kw) ? enItems[ch].kw : [])
                idx.push({
                    ch: ch,
                    item: null,
                    trNorm: cleanEmojiQuery(trRaw),
                    origNorm: cleanEmojiQuery(origRaw),
                    origLower: origRaw ? String(origRaw).toLowerCase() : "",
                    kwNorms: kwsRaw.map(cleanEmojiQuery)
                })
            }
        }
        root._emojiSearchIndex = idx
    }

    function emojiFilterItems(query) {
        if (resultsList) resultsList.mouseNavActive = false
        var ed = emojiDataLoader.item
        if (!ed) {
            emojiFilteredItems = []
            emojiSelectedIndex = 0
            emojiFilteredItemsChanged()
            return
        }
        var q = cleanEmojiQuery(query)
        if (q === "") {
            var cat = (ed.categories && emojiActiveCategory >= 0 && emojiActiveCategory < ed.categories.length)
                ? ed.categories[emojiActiveCategory]
                : null
            if (cat && cat.id === "recent") {
                emojiFilteredItems = emojiRecentList.slice()
            } else {
                var catId = cat ? cat.id : "smileys"
                var list = (ed.emojiByCategory && ed.emojiByCategory[catId]) ? ed.emojiByCategory[catId] : []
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

        if (root._emojiSearchIndex.length === 0) {
            root._rebuildEmojiIndex()
        }

        var tokens = q.split(/\s+/).filter(t => t.length > 0)
        var scored = []
        var idx = root._emojiSearchIndex

        for (var i = 0; i < idx.length; i++) {
            var entry = idx[i]
            var trName = entry.trNorm
            var origName = entry.origNorm
            var origLower = entry.origLower
            var kws = entry.kwNorms

            var score = 0
            var match = true
            for (var t = 0; t < tokens.length; t++) {
                var tok = tokens[t]
                var tokScore = 0
                if (kws.indexOf(tok) !== -1) {
                    tokScore += 2500
                }
                if (origName === tok || origLower === tok) {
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
                scored.push({ idxEntry: entry, score: score })
            }
        }
        scored.sort((a, b) => b.score - a.score)
        var limit = Math.min(scored.length, 100)
        var topItems = []
        for (var j = 0; j < limit; j++) {
            var idxEntry = scored[j].idxEntry
            if (!idxEntry.item) idxEntry.item = buildEmojiItem(idxEntry.ch)
            if (idxEntry.item) topItems.push(idxEntry.item)
        }
        emojiFilteredItems = topItems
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
        } else if (item.supportsSkinTone && selectedActionIndex >= 1 && selectedActionIndex <= 5 && emojiDataLoader.item) {
            em = emojiDataLoader.item.applySkinTone(item.emoji, emojiDataLoader.item.skinToneModifiers[selectedActionIndex - 1])
        }

        var recentItem = buildEmojiItem(em) || item
        var newRecent = [recentItem]
        for (var i = 0; i < emojiRecentList.length && newRecent.length < 32; i++) {
            if (emojiRecentList[i].emoji !== em) newRecent.push(emojiRecentList[i])
        }
        emojiRecentList = newRecent
        saveEmojiRecents()

        if (typeof DependencyService !== "undefined" && !DependencyService.require("wl-copy", "Clipboard")) {
            root.hide()
            return
        }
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
        if (!shell) return;
        var focused = resolveFocusedScreen();
        if (shell.active && !shell.isClosing && root._ownsShell) {
            if (isDifferentMonitor(focused)) {
                migrateToMonitor(focused);
            }
            if (clipMode) {
                var current = shell.searchInput.text;
                shell.searchInput.text = ";" + (current.startsWith(":") ? current.slice(1) : current);
            } else if (!emojiMode) {
                shell.searchInput.text = ";" + shell.searchInput.text;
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
    }

    Connections {
        target: AppService
        function onEnable_calculatorChanged() {
            if (root.active && !root.clipMode && !root.emojiMode && shell) root.filterApps(shell.searchInput.text)
        }
        function onEnable_bangsChanged() {
            if (root.active && !root.clipMode && !root.emojiMode && shell) root.filterApps(shell.searchInput.text)
        }
    }

    Connections {
        target: I18n
        function onCurrentLanguageChanged() {
            if (root.emojiMode && shell) {
                root.emojiFilterItems(shell.searchInput.text.startsWith(";") ? shell.searchInput.text.slice(1) : "")
            }
        }
    }

    function show(prefill) {
        if (!shell) return;
        var focused = resolveFocusedScreen();
        if (shell.active && !shell.isClosing && root._ownsShell) {
            if (isDifferentMonitor(focused)) {
                migrateToMonitor(focused);
                if (typeof prefill === "string" && prefill !== "")
                    Qt.callLater(() => { shell.searchInput.text = prefill });
                return;
            }
            // Ya abierto en el mismo monitor: si está en clipMode o emojiMode, quitar el prefijo para ir a modo apps
            if (clipMode) {
                var current = shell.searchInput.text;
                shell.searchInput.text = current.startsWith(":") ? current.slice(1) : current;
            } else if (emojiMode) {
                var current2 = shell.searchInput.text;
                shell.searchInput.text = current2.startsWith(";") ? current2.slice(1) : current2;
            }
            // Si ya está en modo apps, no hacer nada
            return;
        }

        var isHandover = shell.active && !shell.isClosing && !root._ownsShell;
        shell.requestOpen(root.ownerId, function(prevBodyH, prevExp) {
            root._sessionOpen = true;
            root._fadingOut = false;
            root._lockEpoch++;
            lockWatcher.running = false;
            lockCheck.running = false;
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
            // Aplicar prefill de forma síncrona y asegurar estado limpio de filtros
            if (typeof prefill === "string" && prefill !== "") {
                shell.searchInput.text = prefill;
            } else {
                shell.resetSearchInput();
                root.clipMode = false;
                root.emojiMode = false;
                root.filterApps("");
            }
            lockCheck.epoch = root._lockEpoch;
            lockCheck.running = true;
        });
    }

    function hide() {
        if (shell && root._ownsShell) shell.closeShell();
    }

    function _doHide() {
        root._sessionOpen = false;
        root._fadingOut = false;
        root._lockEpoch++;
        lockWatcher.running = false;
        lockCheck.running = false;
        searchDebounceTimer.stop();
        root._pendingSearchText = "";
        calcDebounce.stop();
        if (qalcProc.running) qalcProc.running = false;
        calcQuery = "";
        calcResult = "";
        bodyFadeAnim.enabled = false;
        root._bodyOpacity = 1.0;
        bodyFadeAnim.enabled = Qt.binding(() => Theme.animationsEnabled && !GamemodeService.gamemodeActive);
        if (shell && root._ownsShell) shell.resetSearchInput();
        baseFiltered = [];
        filteredApps = [];
        filteredAppsChanged();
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
        if (root._clipPreviewDirty) {
            root._clipPreviewDirty = false;
            Quickshell.execDetached(["/bin/sh", "-c", "cd /tmp/qs-cliphist-preview 2>/dev/null && set -- $(ls -1t 2>/dev/null) && [ $# -gt 15 ] && shift 15 && rm -f -- \"$@\""]);
        }
        // Preservar clipAllItems y clipFilteredItems en memoria para apertura caliente e instantánea
        Quickshell.execDetached(["rm", "-f", lockFile]);
    }

    function toggle() {
        if (!shell) return;
        var focused = resolveFocusedScreen();
        if (shell.active && !shell.isClosing && root._ownsShell) {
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
        if (!shell) return;
        var focused = resolveFocusedScreen();
        if (shell.active && !shell.isClosing && root._ownsShell) {
            if (isDifferentMonitor(focused)) {
                migrateToMonitor(focused);
            }
            // Ya abierto: si está en modo emoji, cambiar ";" por ":" para ir a clipboard
            if (emojiMode) {
                var current = shell.searchInput.text;
                shell.searchInput.text = ":" + (current.startsWith(";") ? current.slice(1) : current);
            } else if (!clipMode) {
                shell.searchInput.text = ":" + shell.searchInput.text;
            } else {
                // Si ya está en clipMode, refrescar novedades de cliphist en background
                if (!clipListProc.running) clipListProc.running = true;
            }
            return;
        }
        var text = (typeof prefill === "string" && prefill !== "") ? ":" + prefill : ":";
        show(text);
    }

    // Calculadora: reconstruir filteredApps = baseFiltered + [calcItem?] + [bangItem?]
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

    // Filtrar apps
    function filterApps(query) {
        calcResult = "";
        searchDebounceTimer.stop();
        root._pendingSearchText = "";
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

        // Detectar bang mode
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
                    var idxEntry = (app && app.id && AppService.appSearchIndex) ? AppService.appSearchIndex[app.id] : null;
                    var appName, appComment, appExec, appGeneric, appKw;
                    if (idxEntry) {
                        appName = idxEntry._normName;
                        appComment = idxEntry._normComment;
                        appExec = idxEntry._normExec;
                        appGeneric = idxEntry._normGeneric;
                        appKw = idxEntry._normKeywords;
                    } else {
                        var meta = (app && app.id && AppService.appMeta) ? (AppService.appMeta[app.id] || {}) : {};
                        appName = cleanText(app.name || "");
                        appComment = cleanText(app.comment || "");
                        appExec = cleanText(app.exec || "");
                        appGeneric = cleanText(meta.generic || app.generic || "");
                        appKw = cleanText((meta.kw || []).join(" "));
                    }
                    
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
            if (typeof DependencyService !== "undefined" && !DependencyService.require("wl-copy", "Clipboard")) {
                root.hide();
                return;
            }
            Quickshell.execDetached(["wl-copy", app.calcValue]);
            root.hide();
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

        command: ["/bin/sh", "-c", "exec qalc -t \"$1\"", "_", qInput]
        running: false

        stdout: SplitParser {
            onRead: (line) => {
                if (!root._sessionOpen || root.clipMode || root.emojiMode) return;
                var r = line.trim();
                if (r !== "" && /[\d.]/.test(r) && !/error|undefined|warning/i.test(r)) {
                    calcResult = r;
                    rebuildFiltered();
                }
            }
        }
        onExited: (code, status) => {
            if (code === 127 || code === 126) {
                if (typeof DependencyService !== "undefined")
                    DependencyService.reportMissing("qalc", "Calculator");
            }
        }

    }

    // Lockfile Processes
    Process {
        id: lockCheck

        property int epoch: 0
        command: ["/bin/sh", "-c", "touch " + lockFile + "; rm -f " + otherLockFile + "; echo new"]
        running: false

        stdout: SplitParser {
            onRead: (line) => {
                if (line.trim() === "new" && root._sessionOpen && root.active && lockCheck.epoch === root._lockEpoch) {
                    lockWatcher.epoch = lockCheck.epoch;
                    lockWatcher.running = true;
                }
            }
        }

    }

    Process {
        id: lockWatcher
        property int epoch: 0
        command: ["/bin/sh", "-c", "exec inotifywait -e delete_self " + lockFile + " 2>/dev/null"]
        running: false
        onExited: (code, status) => {
            if (code === 127 || code === 126) {
                if (typeof DependencyService !== "undefined")
                    DependencyService.reportMissing("inotifywait", "Launcher");
                return;
            }
            if (code !== 0) return;
            if (root._sessionOpen && root.active && !root._fadingOut && lockWatcher.epoch === root._lockEpoch) {
                root.hide();
            }
        }
    }

    // Procesos Clipboard
    Process {
        id: clipListProc
        command: ["/bin/sh", "-c", "exec cliphist list"]
        running: false

        property var _incomingBuffer: []

        onStarted: {
            _incomingBuffer = []
        }

        stdout: SplitParser {
            onRead: line => {
                if (!line) return
                if (clipListProc._incomingBuffer.length >= 200) return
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
                var displayStr = content.length > 240 ? (content.slice(0, 240) + "…") : content
                var clean = root.cleanText(content.length > 512 ? content.slice(0, 512) : content)
                clipListProc._incomingBuffer.push({
                    isImage: isImage,
                    clipId: id,
                    clipExt: ext,
                    imgPath: isImage ? ("/tmp/qs-cliphist-preview/" + id + "." + ext) : "",
                    display: displayStr,
                    meta: displayStr,
                    cleanHay: clean,
                    value: line
                })

                // Fast-path arranque en frío: si la lista está completamente vacía,
                // pintar de inmediato las primeras 16 filas para respuesta visual instantánea.
                if (root.clipAllItems.length === 0 && clipListProc._incomingBuffer.length === 16) {
                    root.clipAllItems = clipListProc._incomingBuffer.slice()
                    root.clipFilterItems(shell.searchInput.text.startsWith(":") ? shell.searchInput.text.slice(1) : "")
                }
            }
        }
        onExited: (code, status) => {
            if (code === 127 || code === 126) {
                _incomingBuffer = []
                root._clipPendingRestart = false
                if (typeof DependencyService !== "undefined")
                    DependencyService.reportMissing("cliphist", "Launcher (Clipboard)")
                return
            }
            if (code !== 0) {
                _incomingBuffer = []
                if (root._clipPendingRestart) {
                    root._clipPendingRestart = false
                    running = true
                }
                return
            }
            if (_incomingBuffer.length > 0) {
                root.clipAllItems = _incomingBuffer
                root.clipFilterItems(shell.searchInput.text.startsWith(":") ? shell.searchInput.text.slice(1) : "")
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
            root._clipPreviewDirty = true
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
        onExited: (code, status) => {
            if (code === 127 || code === 126) {
                if (typeof DependencyService !== "undefined")
                    DependencyService.reportMissing("cliphist", "Launcher (Clipboard)")
            }
        }
    }


    readonly property int _maxVisible: 8
    readonly property int _itemH: 48
    readonly property int _emojiCatBarH: 42
    readonly property int _activeLen: clipMode ? clipFilteredItems.length : (emojiMode ? emojiFilteredItems.length : filteredApps.length)
    readonly property int _activeRowH: clipMode ? clipRowH : _itemH
    readonly property int _resultsH: {
        if (emojiMode) {
            var count = Math.min(Math.max(_activeLen, 1), _maxVisible)
            return _emojiCatBarH + count * _activeRowH + 16
        }
        if (_activeLen > 0) {
            return Math.min(_activeLen, clipMode ? clipMaxVisible : _maxVisible) * _activeRowH + (clipMode && _clipConf.showShortcutHint ? 38 : 16)
        }
        return 0
    }

    // Bindings hacia la ventana compartida (activos sólo cuando "app" posee el shell)
    Binding { target: root.shell; property: "pillWidth"; value: 560; when: root._ownsShell }
    Binding { target: root.shell; property: "pillHeight"; value: 56; when: root._ownsShell }
    Binding { target: root.shell; property: "pillAnchor"; value: "center"; when: root._ownsShell }
    Binding { target: root.shell; property: "marginTop"; value: 80; when: root._ownsShell }
    Binding { target: root.shell; property: "marginBottom"; value: 80; when: root._ownsShell }
    Binding { target: root.shell; property: "bodyHeight"; value: root._resultsH; when: root._ownsShell }
    Binding { target: root.shell; property: "expanded"; value: root._activeLen > 0 || root.emojiMode; when: root._ownsShell }
    Binding { target: root.shell; property: "bgOpacity"; value: AppService.effectiveBgOpacity; when: root._ownsShell }
    Binding { target: root.shell; property: "compactRadius"; value: AppService.effectiveCompactRadius; when: root._ownsShell }
    Binding { target: root.shell; property: "expandedRadius"; value: AppService.effectiveExpandedRadius; when: root._ownsShell }
    Binding { target: root.shell; property: "adaptiveHighlightContrast"; value: AppService.adaptive_highlight_contrast; when: root._ownsShell }
    Binding { target: root.shell; property: "highContrastHighlight"; value: AppService.high_contrast_highlight; when: root._ownsShell }
    Binding { target: root.shell; property: "backdropTriggerKey"; value: (root.shell ? root.shell.searchInput.text : "") + "|" + Math.round(root.shell ? root.shell.cardHeight : 0); when: root._ownsShell }
    Binding { target: root.shell; property: "iconSource"; value: Theme.iconsPath + (root.emojiMode ? "smile.svg" : (root.clipMode ? "clipboard.svg" : (root.bangMode ? "travel-explore.svg" : "search.svg"))); when: root._ownsShell }
    Binding { target: root.shell; property: "iconColor"; value: (root.emojiMode || root.clipMode) ? Theme.accent : (root.bangMode ? Theme.color2 : Theme.text); when: root._ownsShell }
    Binding { target: root.shell; property: "iconOpacity"; value: (root.emojiMode || root.clipMode) ? 1.0 : 0.5; when: root._ownsShell }
    Binding { target: root.shell; property: "iconMipmap"; value: false; when: root._ownsShell }
    Binding { target: root.shell; property: "showPlaceholder"; value: root.shell ? (root.emojiMode ? root.shell.searchInput.text === ";" : (root.clipMode ? root.shell.searchInput.text === ":" : root.shell.searchInput.text.length === 0)) : true; when: root._ownsShell }
    Binding {
        target: root.shell
        property: "placeholderText"
        value: root.emojiMode
            ? I18n.t("emoji.search_placeholder", "Buscar…")
            : (root.clipMode
                ? I18n.t("launcher.clip_placeholder")
                : (_deCount > 0 ? I18n.t("launcher.search_placeholder") + " (" + _deCount + " " + I18n.t("launcher.apps", "apps") + ")" : I18n.t("launcher.search_placeholder")))
        when: root._ownsShell
    }
    Binding { target: root.shell; property: "passwordMode"; value: false; when: root._ownsShell }
    Binding { target: root.shell; property: "sendActive"; value: root._activeLen > 0; when: root._ownsShell }
    Binding { target: root.shell; property: "resultsListItem"; value: resultsList; when: root._ownsShell }

    Connections {
        target: root.shell
        function onClosed() {
            if (root._sessionOpen || root._ownsShell || root._fadingOut || root.clipMode || root.emojiMode || root.filteredApps.length > 0) {
                root._doHide();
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
                root._doHide();
            }
        }
    }

    property string _pendingSearchText: ""

    Timer {
        id: searchDebounceTimer
        interval: 45
        repeat: false
        onTriggered: root._applySearchText(root._pendingSearchText)
    }

    function _applySearchText(text) {
        if (text.startsWith(";")) {
            root.emojiFilterItems(text.slice(1))
        } else if (text.startsWith(":")) {
            root.clipFilterItems(text.slice(1))
        } else {
            root.filterApps(text)
        }
    }

    function _flushSearchDebounce() {
        if (searchDebounceTimer.running) {
            searchDebounceTimer.stop()
            root._applySearchText(root._pendingSearchText)
        }
    }

    Connections {
        target: root.shell
        enabled: root._ownsShell

        function onEscapePressed() { root.hide(); }
        function onSendClicked() {
            root._flushSearchDebounce()
            root.emojiMode ? root.emojiLaunchSelected() : (root.clipMode ? root.clipLaunchSelected() : root.launchSelected())
        }

        function onSearchTextChanged(text) {
            root._pendingSearchText = text
            if (text.startsWith(";")) {
                root.emojiMode = true
                root.clipMode = false
                root.bangMode = false
                root.currentBangMatch = null
                calcDebounce.stop()
                root.calcResult = ""
                if (text === ";") {
                    searchDebounceTimer.stop()
                    root.emojiFilterItems("")
                } else {
                    searchDebounceTimer.restart()
                }
            } else if (text.startsWith(":")) {
                root.clipMode = true
                root.emojiMode = false
                root.bangMode = false
                root.currentBangMatch = null
                calcDebounce.stop()
                root.calcResult = ""
                if (text === ":") {
                    searchDebounceTimer.stop()
                    root.clipFilterItems("")
                } else {
                    searchDebounceTimer.restart()
                }
            } else {
                root.emojiMode = false
                root.clipMode = false
                if (text === "") {
                    searchDebounceTimer.stop()
                    root.filterApps("")
                } else {
                    searchDebounceTimer.restart()
                }
            }
        }

        function onReturnPressed() {
            root._flushSearchDebounce()
            if (root.emojiMode) { root.emojiLaunchSelected() }
            else if (root.clipMode) { root.clipLaunchSelected() }
            else if (root.selectedActionIndex > 0 && root.filteredApps.length > 0) {
                AppService.launchAction(root.filteredApps[root.selectedIndex].id, root.selectedActionIndex - 1)
                root.hide()
            } else { root.launchSelected() }
        }

        function onUpPressed() {
            resultsList.registerNavKey()
            if (root.emojiMode) {
                if (root.emojiFilteredItems.length > 0) {
                    root.emojiSelectedIndex = root.emojiSelectedIndex <= 0 ? root.emojiFilteredItems.length - 1 : root.emojiSelectedIndex - 1
                    root.selectedActionIndex = 0
                }
            } else if (root.clipMode) {
                if (root.clipFilteredItems.length > 0)
                    root.clipSelectedIndex = root.clipSelectedIndex <= 0 ? root.clipFilteredItems.length - 1 : root.clipSelectedIndex - 1
            } else {
                if (root.filteredApps.length > 0) {
                    root.selectedIndex = root.selectedIndex <= 0 ? root.filteredApps.length - 1 : root.selectedIndex - 1
                    root.selectedActionIndex = 0
                }
            }
        }

        function onDownPressed() {
            resultsList.registerNavKey()
            if (root.emojiMode) {
                if (root.emojiFilteredItems.length > 0) {
                    root.emojiSelectedIndex = root.emojiSelectedIndex >= root.emojiFilteredItems.length - 1 ? 0 : root.emojiSelectedIndex + 1
                    root.selectedActionIndex = 0
                }
            } else if (root.clipMode) {
                if (root.clipFilteredItems.length > 0)
                    root.clipSelectedIndex = root.clipSelectedIndex >= root.clipFilteredItems.length - 1 ? 0 : root.clipSelectedIndex + 1
            } else {
                if (root.filteredApps.length > 0) {
                    root.selectedIndex = root.selectedIndex >= root.filteredApps.length - 1 ? 0 : root.selectedIndex + 1
                    root.selectedActionIndex = 0
                }
            }
        }

        function onTabPressed(event) {
            if (root.emojiMode && emojiDataLoader.item && emojiDataLoader.item.categories && emojiDataLoader.item.categories.length > 0) {
                root.emojiActiveCategory = (root.emojiActiveCategory + 1) % emojiDataLoader.item.categories.length
                root.selectedActionIndex = 0
                shell.searchInput.text = ";"
                root.emojiFilterItems("")
                event.accepted = true
            }
        }

        function onBacktabPressed(event) {
            if (root.emojiMode && emojiDataLoader.item && emojiDataLoader.item.categories && emojiDataLoader.item.categories.length > 0) {
                root.emojiActiveCategory = (root.emojiActiveCategory - 1 + emojiDataLoader.item.categories.length) % emojiDataLoader.item.categories.length
                root.selectedActionIndex = 0
                shell.searchInput.text = ";"
                root.emojiFilterItems("")
                event.accepted = true
            }
        }

        function onLeftPressed(event) {
            if (root.emojiMode) {
                var currentItem = (root.emojiFilteredItems && root.emojiSelectedIndex >= 0 && root.emojiSelectedIndex < root.emojiFilteredItems.length) ? root.emojiFilteredItems[root.emojiSelectedIndex] : null
                if (currentItem && currentItem.supportsSkinTone) {
                    root.selectedActionIndex = root.selectedActionIndex <= 0 ? 5 : root.selectedActionIndex - 1
                    event.accepted = true
                    return
                }
            } else if (!root.clipMode && root.filteredApps.length > 0) {
                var actCount = AppService.getActions(root.filteredApps[root.selectedIndex].id).length
                if (actCount > 0) { root.selectedActionIndex = root.selectedActionIndex <= 0 ? actCount : root.selectedActionIndex - 1; event.accepted = true; return }
            }
        }

        function onRightPressed(event) {
            if (root.emojiMode) {
                var currentItem = (root.emojiFilteredItems && root.emojiSelectedIndex >= 0 && root.emojiSelectedIndex < root.emojiFilteredItems.length) ? root.emojiFilteredItems[root.emojiSelectedIndex] : null
                if (currentItem && currentItem.supportsSkinTone) {
                    root.selectedActionIndex = root.selectedActionIndex >= 5 ? 0 : root.selectedActionIndex + 1
                    event.accepted = true
                    return
                }
            } else if (!root.clipMode && root.filteredApps.length > 0) {
                var actCount = AppService.getActions(root.filteredApps[root.selectedIndex].id).length
                if (actCount > 0) { root.selectedActionIndex = root.selectedActionIndex >= actCount ? 0 : root.selectedActionIndex + 1; event.accepted = true; return }
            }
        }

        function onKeyPressed(event) {
            if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_1) {
                if (root.clipMode) { root.clipDeleteSelected(); event.accepted = true }
            } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_2) {
                if (root.clipMode) { root.clipWipeAll(); event.accepted = true }
            }
        }
    }

    Item {
        id: appBody
        parent: root.shell ? root.shell.bodyParent : null
        anchors.fill: parent
        visible: (root._ownsShell || root._fadingOut) && opacity > 0.001
        opacity: root._bodyOpacity

        // Barra de categorías de emojis
        Item {
            id: emojiCategoryBar
            visible: root.emojiMode
            height: visible ? 42 : 0
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                leftMargin: 16
                rightMargin: 16
            }

            Rectangle {
                id: catPill
                readonly property int catCount: (emojiDataLoader.item && emojiDataLoader.item.categories) ? emojiDataLoader.item.categories.length : 9
                readonly property real btnWidth: catCount > 0 ? Math.floor((catRow.width - catRow.spacing * (catCount - 1)) / catCount) : 0
                y: 4
                x: root.emojiActiveCategory * (btnWidth + catRow.spacing)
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
                    model: (emojiDataLoader.item && emojiDataLoader.item.categories) ? emojiDataLoader.item.categories : []

                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        readonly property bool isActive: root.emojiActiveCategory === index

                        width: catPill.btnWidth
                        height: 34
                        anchors.verticalCenter: parent.verticalCenter
                        radius: 8
                        color: (!isActive && catHov.hovered)
                            ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                            : "transparent"

                        Behavior on color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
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
                                root.emojiActiveCategory = index
                                root.selectedActionIndex = 0
                                shell.searchInput.text = ";"
                                root.emojiFilterItems("")
                                shell.focusInput()
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            visible: root.emojiMode ? AppService.show_separator : (root._activeLen > 0 && AppService.show_separator)
            opacity: (root.emojiMode ? AppService.show_separator : (root._activeLen > 0 && AppService.show_separator)) ? 1 : 0
            height: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
            anchors {
                top: root.emojiMode ? emojiCategoryBar.bottom : parent.top
                left: parent.left; leftMargin: 16
                right: parent.right; rightMargin: 16
            }
            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 150 }
            }
        }

        Text {
            id: clipHintBar
            visible: root.clipMode && _clipConf.showShortcutHint && root._activeLen > 0
            anchors { top: parent.top; left: parent.left; leftMargin: 20; right: parent.right; rightMargin: 20 }
            height: visible ? 22 : 0
            verticalAlignment: Text.AlignVCenter
            text: "Enter: copiar  ·  Ctrl+1: borrar  ·  Ctrl+2: wipe"
            color: Theme.muted
            font { pixelSize: Theme.fontSizeBody; family: Theme.fontFamily }
            elide: Text.ElideRight
        }

        Item {
            id: resultsContainer
            visible: root._activeLen > 0 || root.emojiMode
            clip: true
            anchors {
                top: root.emojiMode ? emojiCategoryBar.bottom : ((root.clipMode && _clipConf.showShortcutHint) ? clipHintBar.bottom : parent.top)
                topMargin: root.emojiMode ? 6 : 8
                left: parent.left;   leftMargin:   8
                right: parent.right; rightMargin:  8
                bottom: parent.bottom; bottomMargin: 8
            }

            Text {
                anchors.centerIn: parent
                visible: root.emojiMode && root.emojiFilteredItems.length === 0
                text: !root.emojiMode ? "" : ((root.emojiActiveCategory === 0 && shell.searchInput.text.trim() === ";")
                    ? I18n.t("emoji.empty.no_recents", "No hay emojis recientes")
                    : I18n.t("emoji.empty.no_results", "Sin resultados").replace("%1", shell.searchInput.text.slice(1).trim()))
                color: Theme.muted
                font { pixelSize: Theme.fontSizeTitle; family: Theme.fontFamily }
            }

            LauncherHighlight {
                id: hlRect
                listView: resultsList
                containerHeight: resultsContainer.height
                scrollbarReservedSpace: resultsList.reservedSpace
                itemTop: curIdx >= 0 ? curIdx * (root.clipMode ? root.clipRowH : root._itemH) : 0
                itemHeight: root.clipMode ? root.clipRowH : root._itemH
                defaultRowHeight: root.clipMode ? root.clipRowH : root._itemH
                baseRadius: AppService.effectiveHighlightRadius
                expandedRadius: AppService.effectiveExpandedRadius
                showIndicator: AppService.show_highlight_indicator
                cardAnimating: Boolean(shell && shell.cardHeightAnimating)
                highContrastMode: root.effectiveHighContrast
            }

            LauncherResultsList {
                id: resultsList
                anchors.fill: parent
                model: root.clipMode ? root.clipFilteredItems : (root.emojiMode ? root.emojiFilteredItems : root.filteredApps)
                currentIndex: root.clipMode ? root.clipSelectedIndex : (root.emojiMode ? root.emojiSelectedIndex : root.selectedIndex)
                defaultRowHeight: root.clipMode ? root.clipRowH : root._itemH
                scrollbarSuppressed: !(shell && shell.scrollbarReady)

                onItemHovered: function(idx) {
                    if (root.emojiMode) {
                        if (root.emojiSelectedIndex !== idx) {
                            root.emojiSelectedIndex = idx
                            root.selectedActionIndex = 0
                        }
                    } else if (root.clipMode) {
                        root.clipSelectedIndex = idx
                        root.clipHoveredIndex = idx
                    } else {
                        root.selectedIndex = idx
                        root.selectedActionIndex = 0
                    }
                }

                onWheelSelectIndex: function(idx) {
                    if (root.emojiMode) {
                        root.emojiSelectedIndex = idx
                        root.selectedActionIndex = 0
                    } else if (root.clipMode) {
                        root.clipSelectedIndex = idx
                        root.clipHoveredIndex = idx
                    } else {
                        root.selectedIndex = idx
                        root.selectedActionIndex = 0
                    }
                }

                onHorizontalWheel: function(deltaX) {
                    if (root.emojiMode) {
                        var currentItem = (root.emojiFilteredItems && root.emojiSelectedIndex >= 0 && root.emojiSelectedIndex < root.emojiFilteredItems.length) ? root.emojiFilteredItems[root.emojiSelectedIndex] : null
                        if (currentItem && currentItem.supportsSkinTone) {
                            if (deltaX < 0) {
                                root.selectedActionIndex = root.selectedActionIndex >= 5 ? 0 : root.selectedActionIndex + 1
                            } else {
                                root.selectedActionIndex = root.selectedActionIndex <= 0 ? 5 : root.selectedActionIndex - 1
                            }
                        }
                    } else if (!root.clipMode && root.filteredApps.length > 0) {
                        var app = root.filteredApps[root.selectedIndex]
                        if (app && app.id) {
                            var actCount = AppService.getActions(app.id).length
                            if (actCount > 0) {
                                if (deltaX < 0) {
                                    root.selectedActionIndex = root.selectedActionIndex >= actCount ? 0 : root.selectedActionIndex + 1
                                } else {
                                    root.selectedActionIndex = root.selectedActionIndex <= 0 ? actCount : root.selectedActionIndex - 1
                                }
                            }
                        }
                    }
                }

            delegate: Rectangle {
                id: rowDelegate
                required property var modelData
                required property int index
                readonly property int rowIndex: index
                readonly property bool isSel: root.emojiMode ? (index === root.emojiSelectedIndex) : (root.clipMode ? (index === root.clipSelectedIndex) : (index === root.selectedIndex))
                readonly property bool isLastItem: index === resultsList.count - 1
                width: resultsList.width - resultsList.reservedSpace
                height: root.clipMode ? root.clipRowH : root._itemH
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
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 100 } }
                HoverHandler {
                    id: rowHov
                    onHoveredChanged: {
                        if (root.clipMode) {
                            if (rowHov.hovered) root.clipHoveredIndex = index
                            else if (root.clipHoveredIndex === index) root.clipHoveredIndex = -1
                        }
                    }
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    hoverEnabled: true
                    onPositionChanged: (mouse) => resultsList.handleItemHover(index, mouse, this)
                    onExited: {
                        if (root.clipMode && root.clipHoveredIndex === index) root.clipHoveredIndex = -1
                    }
                    onClicked: {
                        if (root.emojiMode) {
                            root.selectedActionIndex = 0
                            root.emojiSelectedIndex = index
                            root.emojiLaunchSelected()
                        }
                        else if (root.clipMode) { root.clipSelectedIndex = index; root.clipLaunchSelected() }
                        else { root.selectedIndex = index; root.launchSelected() }
                    }
                }
                Item {
                    visible: root.clipMode
                    anchors.fill: parent
                    Text {
                        visible: modelData.isImage === true
                        anchors { left: parent.left; leftMargin: 16; right: clipDelBtn.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        text: "[IMAGEN  ·  " + root.formatImageMeta(modelData.meta || "") + "]"
                        color: isSel ? root.selectionFgColor(Theme.accent) : Theme.accent; font { pixelSize: Theme.fontSizeSubheading; family: Theme.fontFamily; italic: true }
                        elide: Text.ElideRight; opacity: isSel ? 1.0 : 0.80
                    }
                    MenuMarqueeText {
                        visible: modelData.isImage !== true
                        anchors { left: parent.left; leftMargin: 16; right: clipDelBtn.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
                        height: implicitHeight
                        text: modelData.display || ""
                        color: isSel ? root.selectionFgColor(Theme.accent) : Theme.text
                        pixelSize: Theme.fontSizeTitle
                        active: isSel && root._windowVisible
                        pauseDuration: 1500
                        msPerPx: 12
                        minDuration: 0
                        animateColor: true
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
                            layer.enabled: root._windowVisible && root.clipMode && !GamemodeService.gamemodeActive
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: isSel ? root.selectionFgColor(Theme.accent) : (delHov.hovered ? Theme.accent : Theme.muted) }
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: { root.clipSelectedIndex = index; root.clipDeleteSelected() }
                        }
                    }
                }
                RowLayout {
                    visible: !root.clipMode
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
                            source: root.resolveAppIcon(modelData)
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
                                    pixelSize: Theme.fontSizeSubheading
                                    bold: true
                                    family: Theme.fontFamily
                                }

                            }

                        }

                    }

                    // Ícono de Emoji
                    Item {
                        visible: modelData.isEmoji === true
                        width: 28
                        height: 28
                        Layout.alignment: Qt.AlignVCenter

                        Text {
                            anchors.centerIn: parent
                            text: modelData.emoji || ""
                            font { pixelSize: Theme.fontSizeDisplay; family: Theme.fontFamily }
                        }
                    }

                    // Ícono de Bang (favicon cacheado)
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
                                font { pixelSize: Theme.fontSizeSubheading; bold: true; family: Theme.fontFamily }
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
                            colorizationColor: isSel ? root.selectionFgColor(Theme.accent) : Theme.accent
                        }

                    }

                    MenuMarqueeText {
                        Layout.fillWidth: true
                        text: modelData.name || ""
                        color: isSel ? root.selectionFgColor(Theme.accent) : Theme.text
                        pixelSize: Theme.fontSizeTitle
                        active: isSel && root._windowVisible
                        pauseDuration: 1500
                        msPerPx: 12
                        minDuration: 0
                        animateColor: true
                    }

                    Row {
                        visible: !!modelData && !modelData.isCalc && !modelData.isBang && !modelData.isEmoji
                        spacing: 8
                        Layout.alignment: Qt.AlignVCenter

                        Repeater {
                            model: (modelData && modelData.id) ? AppService.getActions(modelData.id) : []
                            delegate: Rectangle {
                                id: actionBtn
                                required property var modelData
                                required property int index
                                readonly property bool isFocused: isSel && root.selectedActionIndex === (index + 1)
                                readonly property bool isActive: actionHov.hovered || isFocused
                                readonly property color pillFg: (isSel && root.effectiveHighContrast) ? Theme.textOn(Theme.accent) : (actionBtn.isActive ? Theme.accent : Theme.text)

                                height: 24
                                width: isActive ? Math.min(220, 24 + actionNameText.implicitWidth + 14) : 24
                                radius: Math.min(12, AppService.effectiveHighlightRadius)
                                color: (isSel && root.effectiveHighContrast)
                                    ? Qt.rgba(pillFg.r, pillFg.g, pillFg.b, isActive ? 0.24 : 0.14)
                                    : (isActive ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10))
                                clip: true

                                Behavior on width {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    SpringAnimation {
                                        spring: 6.5
                                        damping: 0.65
                                        mass: 0.50
                                        epsilon: 0.25
                                    }
                                }
                                Behavior on color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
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
                                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                                NumberAnimation { duration: 150 }
                                            }
                                            layer.enabled: root._windowVisible
                                            layer.effect: MultiEffect {
                                                colorization: 1.0
                                                colorizationColor: actionBtn.pillFg
                                            }
                                        }

                                        Text {
                                            anchors.bottom: parent.bottom
                                            anchors.right: parent.right
                                            anchors.bottomMargin: -4
                                            anchors.rightMargin: -1
                                            text: (index + 1).toString()
                                            font { pixelSize: Theme.fontSizeCaption; bold: true; family: Theme.fontFamily }
                                            color: actionBtn.pillFg
                                            Behavior on color {
                                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                                ColorAnimation { duration: 150 }
                                            }
                                        }
                                    }

                                    Text {
                                        id: actionNameText
                                        visible: actionBtn.width > 28
                                        opacity: Math.max(0.0, Math.min(1.0, (actionBtn.width - 24) / 36))
                                        text: modelData.name || ""
                                        color: (isSel && root.effectiveHighContrast) ? Theme.textOn(Theme.accent) : Theme.accent
                                        font { pixelSize: Theme.fontSizeBody; family: Theme.fontFamily; bold: true }
                                        elide: Text.ElideRight
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (rowDelegate.modelData && rowDelegate.modelData.id) {
                                            AppService.launchAction(rowDelegate.modelData.id, actionBtn.index);
                                            root.hide();
                                        }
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
                            model: (emojiDataLoader.item && emojiDataLoader.item.skinToneModifiers) ? emojiDataLoader.item.skinToneModifiers : []
                            delegate: Rectangle {
                                id: skinBtn
                                required property var modelData
                                required property int index
                                readonly property string variantEmoji: (emojiDataLoader.item && rowDelegate.modelData && rowDelegate.modelData.emoji)
                                    ? emojiDataLoader.item.applySkinTone(rowDelegate.modelData.emoji, modelData)
                                    : ""
                                readonly property string skinName: (root.skinToneNames && index < root.skinToneNames.length) ? root.skinToneNames[index] : ""
                                readonly property bool isFocused: rowDelegate.isSel && root.selectedActionIndex === (index + 1)
                                readonly property bool isActive: skinHov.hovered || isFocused
                                readonly property color skinFg: (rowDelegate.isSel && root.effectiveHighContrast) ? Theme.textOn(Theme.accent) : Theme.accent

                                height: 24
                                width: isActive ? Math.min(160, 26 + skinNameText.implicitWidth + 14) : 26
                                radius: Math.min(12, AppService.effectiveHighlightRadius)
                                color: (rowDelegate.isSel && root.effectiveHighContrast)
                                    ? Qt.rgba(skinFg.r, skinFg.g, skinFg.b, isActive ? 0.24 : 0.14)
                                    : (isActive
                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10))
                                clip: true

                                Behavior on width {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    SpringAnimation {
                                        spring: 6.5
                                        damping: 0.65
                                        mass: 0.50
                                        epsilon: 0.25
                                    }
                                }
                                Behavior on color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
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
                                            font { pixelSize: Theme.fontSizeSubheading; family: Theme.fontFamily }
                                        }
                                    }

                                    Text {
                                        id: skinNameText
                                        visible: skinBtn.width > 28
                                        opacity: Math.max(0.0, Math.min(1.0, (skinBtn.width - 26) / 30))
                                        text: skinBtn.skinName
                                        color: skinBtn.skinFg
                                        font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily; bold: true }
                                        elide: Text.ElideRight
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.emojiSelectedIndex = rowDelegate.rowIndex
                                        root.emojiLaunchSelected(skinBtn.variantEmoji)
                                    }
                                }
                            }
                        }
                    }
                }

            }

            }

        }

    }

    // Preview de imagen (solo modo clipboard)
    Rectangle {
        id: previewPopup
        parent: root.shell ? root.shell.overlayParent : null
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
            if (!shell) return 0
            switch (pos) {
                case "left":   return Math.max(8, shell.pillX - prevW - 16)
                case "top":
                case "bottom": return shell.pillX + (shell.pillWidth - prevW) / 2
                default:       return Math.min(shell.windowWidth - prevW - 8, shell.pillX + shell.pillWidth + 16)
            }
        }
        y: {
            if (!shell) return 0
            switch (pos) {
                case "top":    return Math.max(8, shell.pillY - prevH - 16)
                case "bottom": return Math.min(shell.windowHeight - prevH - 8, shell.pillY + shell.cardHeight + 16)
                default:       return Math.max(8, Math.min(shell.windowHeight - prevH - 8, shell.pillY + shell.cardHeight/2 - prevH/2))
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
        visible: (root._ownsShell || root._fadingOut) && opacity > 0.001
        opacity: (_ready && root.clipMode && root.activePreviewSource !== "") ? root._bodyOpacity : 0.0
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
        layer.enabled: root._windowVisible && root.clipMode && root.activePreviewSource !== "" && opacity > 0.001 && !GamemodeService.gamemodeActive
        layer.effect: MultiEffect {
            shadowEnabled: false; shadowColor: "#C0000000"
            shadowBlur: 0.75; shadowVerticalOffset: 10; shadowHorizontalOffset: 0
        }
        Image {
            anchors.fill: parent; anchors.margins: 10
            source: root.clipMode && root.activePreviewSource !== "" ? root.activePreviewSource : ""
            fillMode: Image.PreserveAspectFit
            smooth: true; mipmap: false; asynchronous: true
            cache: false
            sourceSize: width > 0 && height > 0 ? Qt.size(width, height) : Qt.size(prevW, prevH)
        }
    }

    Component.onDestruction: {
        searchDebounceTimer.stop()
        emojiUnloadTimer.stop()
        if (qalcProc.running)        qalcProc.running        = false
        if (lockCheck.running)       lockCheck.running       = false
        if (lockWatcher.running)     lockWatcher.running     = false
        if (clipListProc.running)    clipListProc.running    = false
        if (clipPreviewDecoder.running) clipPreviewDecoder.running = false
    }
}
