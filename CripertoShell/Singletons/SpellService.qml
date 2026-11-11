pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0
import "."
import "SpellLogic.js" as SpellLogic

Singleton {
    id: root

    property bool available: false
    property var installedDicts: []
    property var installedLanguages: []
    property int cacheRevision: 0

    readonly property string baseDir: {
        var p = Quickshell.shellDir ? Quickshell.shellDir.toString().replace("file://", "") : "";
        while (p.endsWith("/Singletons") || p.endsWith("/modules/settings") || p.endsWith("/modules")) {
            p = p.substring(0, p.lastIndexOf("/"));
        }
        return p || ((Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/CripertoShell");
    }

    readonly property string qsHelperBin: baseDir + "/bin/qs-helper"
    readonly property string dictsStampPath: baseDir + "/languages/spellcheck/.dicts_stamp"
    readonly property string personalDictPath: baseDir + "/languages/spellcheck/personal.txt"

    // Vigilancia reactiva de cambios en diccionarios instalados/eliminados entre procesos
    FileView {
        id: dictsStampWatcher
        path: root.dictsStampPath
        watchChanges: true
        preload: true
        onFileChanged: {
            root.refreshDicts();
        }
    }

    // ── Cache de palabras y sesión ───────────────────────────────────────
    property var _wordCache: ({})
    property var _sessionIgnored: ({})
    property var _queryQueue: []
    property var _currentQuery: null
    property string _currentStdoutBuf: ""
    property bool _pendingRefresh: false

    // ── Detección de diccionarios instalados ──────────────────────────────
    Process {
        id: listDictsProc
        command: [root.qsHelperBin, "spell", "list"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var data = JSON.parse(text);
                    if (Array.isArray(data)) {
                        root.installedDicts = data;
                        var langs = [];
                        for (var i = 0; i < data.length; i++) {
                            if (data[i].installed && data[i].code) {
                                langs.push(data[i].code);
                            }
                        }
                        root.installedLanguages = langs;
                        root._updateHunspellProcess();
                    }
                } catch (e) {
                    console.warn("[SpellService] Error listando diccionarios:", e);
                }
                if (root._pendingRefresh) {
                    root._pendingRefresh = false;
                    Qt.callLater(() => { root.refreshDicts(); });
                }
            }
        }
        Component.onDestruction: { running = false; }
    }

    function refreshDicts() {
        if (listDictsProc.running) {
            root._pendingRefresh = true;
            return;
        }
        listDictsProc.running = true;
    }

    Component.onCompleted: {
        refreshDicts();
    }

    Component.onDestruction: {
        for (var i = 0; i < hunspellWorkers.count; i++) {
            var w = hunspellWorkers.objectAt(i);
            if (w && typeof w.stopProcess === "function") {
                w.stopProcess();
            }
        }
    }

    // ── Gestión de los workers Hunspell persistentes ──────────────────────
    property var _activeEffectiveLangs: []
    property var _pendingWordQueries: []

    Connections {
        target: SpellConfig
        function onEffectiveLanguagesChanged() {
            root._updateHunspellProcess();
        }
        function onEnabledChanged() {
            root._updateHunspellProcess();
        }
        function onPrimaryLanguageChanged() {
            root._updateHunspellProcess();
        }
    }

    function _resolveSingleDictPath(code) {
        if (!code) return "";
        for (var j = 0; j < root.installedDicts.length; j++) {
            if (root.installedDicts[j].code === code && root.installedDicts[j].installed) {
                return root.installedDicts[j].path;
            }
        }
        return root.baseDir + "/languages/spellcheck/dicts/" + code;
    }

    function _resolveDictPaths(langs) {
        if (!Array.isArray(langs) || langs.length === 0) return "";
        var paths = [];
        for (var i = 0; i < langs.length; i++) {
            paths.push(_resolveSingleDictPath(langs[i]));
        }
        return paths.join(",");
    }

    function getEffectiveLanguages() {
        var sys = (typeof SpellConfig !== "undefined" && SpellConfig.systemLocale) ? SpellConfig.systemLocale : "es_AR";
        var dis = (typeof SpellConfig !== "undefined" && SpellConfig.disabledLanguages) ? SpellConfig.disabledLanguages : "";
        var prim = (typeof SpellConfig !== "undefined" && SpellConfig.primaryLanguage) ? SpellConfig.primaryLanguage : "";
        return SpellLogic.resolveEffectiveLanguages(sys, {
            disabledLanguages: dis,
            primaryLanguage: prim
        }, root.installedLanguages);
    }

    function _updateHunspellProcess() {
        if (typeof SpellConfig !== "undefined" && !SpellConfig.enabled) {
            root._activeEffectiveLangs = [];
            root.available = false;
            return;
        }

        var langs = root.getEffectiveLanguages();
        if (JSON.stringify(root._activeEffectiveLangs) !== JSON.stringify(langs)) {
            root._activeEffectiveLangs = langs;
            root._wordCache = {};
            root.cacheRevision++;
        }
        root.available = (langs.length > 0);

        if (root.available && root._pendingWordQueries.length > 0) {
            Qt.callLater(() => {
                var pending = root._pendingWordQueries.slice();
                root._pendingWordQueries = [];
                for (var p = 0; p < pending.length; p++) {
                    root.checkWord(pending[p].word, pending[p].callback);
                }
            });
        }
    }

    Instantiator {
        id: hunspellWorkers
        model: root._activeEffectiveLangs
        delegate: Item {
            id: workerItem
            required property string modelData
            required property int index

            readonly property string langCode: modelData
            readonly property string dictPath: root._resolveSingleDictPath(modelData)
            property bool ready: false

            property var queue: []
            property var currentQuery: null

            function stopProcess() {
                if (proc.running) {
                    proc.running = false;
                }
            }

            Process {
                id: proc
                command: [
                    "hunspell", "-a",
                    "-d", workerItem.dictPath,
                    "-p", root.personalDictPath
                ]
                running: workerItem.dictPath !== "" && (typeof SpellConfig === "undefined" || SpellConfig.enabled)
                stdinEnabled: true

                onStarted: {
                    workerItem.ready = true;
                    workerItem.pump();
                }

                onExited: {
                    workerItem.ready = false;
                    workerItem.currentQuery = null;
                    workerWatchdog.stop();
                }

                stdout: SplitParser {
                    splitMarker: "\n\n"
                    onRead: (chunk) => {
                        if (!chunk || !workerItem.currentQuery) return;
                        var parsed = SpellLogic.parseHunspellResponse(chunk);
                        var res = parsed.length > 0 ? parsed[0] : { ok: true, suggestions: [] };
                        var q = workerItem.currentQuery;
                        workerItem.currentQuery = null;
                        workerWatchdog.stop();
                        if (typeof q.callback === "function") {
                            try {
                                q.callback(res);
                            } catch (e) {
                                console.warn("[SpellService] Error en callback de worker:", e);
                            }
                        }
                        workerItem.pump();
                    }
                }

                stderr: SplitParser {
                    onRead: (line) => {
                        console.warn("[SpellService worker stderr]", workerItem.langCode, line);
                    }
                }
            }

            Timer {
                id: workerWatchdog
                interval: 3500
                repeat: false
                onTriggered: {
                    if (workerItem.currentQuery) {
                        console.warn("[SpellService] Watchdog timeout en worker", workerItem.langCode, workerItem.currentQuery.word);
                        var q = workerItem.currentQuery;
                        workerItem.currentQuery = null;
                        if (typeof q.callback === "function") {
                            try { q.callback({ ok: true, suggestions: [] }); } catch (e) {}
                        }
                    }
                    if (proc.running) {
                        proc.running = false;
                        Qt.callLater(() => {
                            if (workerItem.dictPath !== "") proc.running = true;
                        });
                    }
                }
            }

            function query(word, cb) {
                queue.push({ word: word, callback: cb });
                pump();
            }

            function pump() {
                if (!ready || !proc.running || currentQuery !== null || queue.length === 0) return;
                currentQuery = queue.shift();
                workerWatchdog.restart();
                try {
                    proc.write("^" + currentQuery.word + "\n");
                } catch (e) {
                    workerWatchdog.stop();
                    currentQuery = null;
                    pump();
                }
            }

            Component.onDestruction: {
                stopProcess();
            }
        }
    }

    // ── API Pública ──────────────────────────────────────────────────────

    /**
     * Consulta una sola palabra (devuelve resultado { ok: bool, suggestions: string[] }).
     */
    function checkWord(word, callback) {
        if (!word || typeof word !== "string") {
            if (typeof callback === "function") callback({ ok: true, suggestions: [] });
            return;
        }

        var w = word.trim();
        if (w === "" || root._sessionIgnored[w] === true) {
            if (typeof callback === "function") callback({ ok: true, suggestions: [] });
            return;
        }

        if (root._wordCache[w] !== undefined) {
            if (typeof callback === "function") callback(root._wordCache[w]);
            return;
        }

        if (typeof SpellConfig !== "undefined" && !SpellConfig.enabled) {
            if (typeof callback === "function") callback({ ok: true, suggestions: [] });
            return;
        }

        var count = hunspellWorkers.count;
        if (count === 0) {
            if (listDictsProc.running) {
                root._pendingWordQueries.push({ word: w, callback: callback });
                return;
            }
            if (typeof callback === "function") callback({ ok: true, suggestions: [] });
            return;
        }

        var resultsByLang = {};
        var pending = count;

        var onAllFinished = function() {
            var anyOk = false;
            for (var c in resultsByLang) {
                if (resultsByLang[c] && resultsByLang[c].ok) {
                    anyOk = true;
                    break;
                }
            }

            if (anyOk) {
                root._wordCache[w] = { ok: true, suggestions: [] };
            } else {
                var sugsMap = {};
                for (var code in resultsByLang) {
                    sugsMap[code] = (resultsByLang[code] && resultsByLang[code].suggestions) ? resultsByLang[code].suggestions : [];
                }
                var primaryLang = (root._activeEffectiveLangs && root._activeEffectiveLangs.length > 0) ? root._activeEffectiveLangs[0] : "";
                var merged = SpellLogic.mergeMultiLangSuggestions(sugsMap, w, primaryLang);
                root._wordCache[w] = { ok: false, suggestions: merged };
            }

            if (typeof callback === "function") {
                callback(root._wordCache[w]);
            }
        };

        for (var i = 0; i < count; i++) {
            var worker = hunspellWorkers.objectAt(i);
            if (!worker) {
                pending--;
                continue;
            }
            (function(wItem) {
                wItem.query(w, function(res) {
                    resultsByLang[wItem.langCode] = res;
                    pending--;
                    if (pending <= 0) {
                        onAllFinished();
                    }
                });
            })(worker);
        }

        if (pending <= 0) {
            onAllFinished();
        }
    }

    /**
     * Revisa un lote de palabras de un bloque. Devuelve mapa { word: { ok, suggestions } }.
     */
    function checkWordsBatch(words, callback) {
        if (!Array.isArray(words) || words.length === 0) {
            if (typeof callback === "function") callback({});
            return;
        }

        var uniqueWords = [];
        var results = {};
        var pendingCount = 0;

        for (var i = 0; i < words.length; i++) {
            var w = words[i];
            if (w && uniqueWords.indexOf(w) === -1) {
                uniqueWords.push(w);
            }
        }

        if (uniqueWords.length === 0) {
            if (typeof callback === "function") callback({});
            return;
        }

        var checkFinished = function() {
            if (pendingCount <= 0 && typeof callback === "function") {
                callback(results);
            }
        };

        for (var j = 0; j < uniqueWords.length; j++) {
            (function(word) {
                if (root._sessionIgnored[word] === true) {
                    results[word] = { ok: true, suggestions: [] };
                    return;
                }
                if (root._wordCache[word] !== undefined) {
                    results[word] = root._wordCache[word];
                    return;
                }

                pendingCount++;
                root.checkWord(word, function(res) {
                    results[word] = res;
                    pendingCount--;
                    checkFinished();
                });
            })(uniqueWords[j]);
        }

        if (pendingCount === 0) {
            checkFinished();
        }
    }

    /**
     * Ignora una palabra durante la sesión actual.
     */
    function ignoreWord(word) {
        if (!word) return;
        var w = word.trim();
        root._sessionIgnored[w] = true;
        root._wordCache[w] = { ok: true, suggestions: [] };
        root.cacheRevision++;
    }

    /**
     * Agrega una palabra al diccionario personal permanente.
     */
    function addToDictionary(word) {
        if (!word) return;
        var w = word.trim();
        root._sessionIgnored[w] = true;
        root._wordCache[w] = { ok: true, suggestions: [] };

        // Guardar en languages/spellcheck/personal.txt
        appendPersonalProc.wordToAdd = w;
        appendPersonalProc.running = true;
    }

    Process {
        id: appendPersonalProc
        property string wordToAdd: ""
        command: ["bash", "-c", 'mkdir -p "$(dirname "$1")" && printf "%s\\n" "$2" >> "$1"', "_", root.personalDictPath, wordToAdd]
        running: false
        onExited: {
            root._wordCache = {};
            root.cacheRevision++;
            // Forzar recreación de workers para recargar el archivo personal.txt
            var savedLangs = root._activeEffectiveLangs ? root._activeEffectiveLangs.slice() : [];
            root._activeEffectiveLangs = [];
            Qt.callLater(() => {
                root._activeEffectiveLangs = savedLangs;
            });
        }
        Component.onDestruction: { running = false; }
    }
}
