pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0
import "."
import "../notes/SpellLogic.js" as SpellLogic

Singleton {
    id: root

    property bool available: false
    property var installedDicts: []
    property var installedLanguages: []
    property int cacheRevision: 0

    readonly property string baseDir: {
        var p = Quickshell.shellDir ? Quickshell.shellDir.toString().replace("file://", "") : "";
        if (p.endsWith("/Singletons") || p.endsWith("/notes")) {
            p = p.substring(0, p.lastIndexOf("/"));
        }
        return p || (Quickshell.env("HOME") + "/.config/quickshell");
    }

    readonly property string dictScriptPath: baseDir + "/scripts/spell-dict.py"
    readonly property string personalDictPath: baseDir + "/languages/spellcheck/personal.txt"

    // ── Cache de palabras y sesión ───────────────────────────────────────
    property var _wordCache: ({})
    property var _sessionIgnored: ({})
    property var _queryQueue: []
    property var _currentQuery: null
    property string _currentStdoutBuf: ""

    // ── Detección de diccionarios instalados ──────────────────────────────
    Process {
        id: listDictsProc
        command: ["python3", root.dictScriptPath, "list"]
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
            }
        }
    }

    function refreshDicts() {
        if (!listDictsProc.running) {
            listDictsProc.running = true;
        }
    }

    Component.onCompleted: {
        refreshDicts();
    }

    Component.onDestruction: {
        if (hunspellProc.running) {
            hunspellProc.running = false;
        }
    }

    // ── Gestión del proceso Hunspell persistente ──────────────────────────
    property var _activeEffectiveLangs: []
    property string _activeDictArg: ""

    Connections {
        target: SpellConfig
        function onEffectiveLanguagesChanged() {
            root._updateHunspellProcess();
        }
        function onEnabledChanged() {
            root._updateHunspellProcess();
        }
    }

    function _resolveDictPaths(langs) {
        if (!Array.isArray(langs) || langs.length === 0) return "";
        var paths = [];
        for (var i = 0; i < langs.length; i++) {
            var code = langs[i];
            var found = null;
            for (var j = 0; j < root.installedDicts.length; j++) {
                if (root.installedDicts[j].code === code && root.installedDicts[j].installed) {
                    found = root.installedDicts[j].path;
                    break;
                }
            }
            if (found) {
                paths.push(found);
            } else {
                paths.push(root.baseDir + "/languages/spellcheck/dicts/" + code);
            }
        }
        return paths.join(",");
    }

    function _updateHunspellProcess() {
        if (!SpellConfig.enabled) {
            if (hunspellProc.running) hunspellProc.running = false;
            root.available = false;
            return;
        }

        var langs = SpellConfig.effectiveLanguages;
        var dictArg = _resolveDictPaths(langs);
        if (!dictArg) {
            root.available = false;
            return;
        }

        if (root._activeDictArg === dictArg && hunspellProc.running) {
            return;
        }

        root._activeDictArg = dictArg;
        root._activeEffectiveLangs = langs;

        // Reiniciar proceso con nuevos diccionarios
        if (hunspellProc.running) {
            hunspellProc.running = false;
        }

        var cmd = ["hunspell", "-a", "-d", dictArg];
        // Si existe archivo personal, pasar parámetro -p
        cmd.push("-p");
        cmd.push(root.personalDictPath);

        hunspellProc.command = cmd;
        hunspellProc.running = true;
        root.available = true;

        // Invalidar cache
        root._wordCache = {};
        root.cacheRevision++;
    }

    Process {
        id: hunspellProc
        command: []
        running: false
        stdinEnabled: true

        onStarted: {
            root.available = true;
            root._currentStdoutBuf = "";
            root._pumpQueue();
        }

        onExited: (code, status) => {
            root._currentQuery = null;
            root._currentStdoutBuf = "";
            watchdogTimer.stop();
        }

        stdout: SplitParser {
            onRead: (line) => {
                if (!line) {
                    // Línea vacía: fin de la respuesta para la palabra actual
                    if (root._currentQuery) {
                        var parsed = SpellLogic.parseHunspellResponse(root._currentStdoutBuf);
                        var res = parsed.length > 0 ? parsed[0] : { ok: true, suggestions: [] };
                        var w = root._currentQuery.word;

                        root._wordCache[w] = {
                            ok: res.ok,
                            suggestions: res.suggestions || []
                        };

                        if (typeof root._currentQuery.callback === "function") {
                            try {
                                root._currentQuery.callback(root._wordCache[w]);
                            } catch (e) {
                                console.warn("[SpellService] Error en callback de consulta:", e);
                            }
                        }

                        root._currentQuery = null;
                        root._currentStdoutBuf = "";
                        watchdogTimer.stop();
                        root._pumpQueue();
                    }
                    return;
                }

                if (line.startsWith("@(#)")) {
                    // Encabezado informativo de versión Hunspell
                    return;
                }

                root._currentStdoutBuf += line + "\n";
            }
        }

        stderr: SplitParser {
            onRead: (line) => {
                // Ignore stderr warnings from Hunspell
            }
        }
    }

    Timer {
        id: watchdogTimer
        interval: 3500
        repeat: false
        onTriggered: {
            if (root._currentQuery) {
                console.warn("[SpellService] Watchdog timeout con palabra:", root._currentQuery.word);
                if (typeof root._currentQuery.callback === "function") {
                    try {
                        root._currentQuery.callback({ ok: true, suggestions: [] });
                    } catch (e) {}
                }
                root._currentQuery = null;
                root._currentStdoutBuf = "";
            }
            if (hunspellProc.running) {
                hunspellProc.running = false;
                Qt.callLater(() => {
                    root._updateHunspellProcess();
                });
            }
        }
    }

    function _pumpQueue() {
        if (!hunspellProc.running || root._currentQuery !== null || root._queryQueue.length === 0) {
            return;
        }

        var item = root._queryQueue.shift();
        if (!item || !item.word) {
            root._pumpQueue();
            return;
        }

        // Si ya está en cache de sesión o memoria
        if (root._sessionIgnored[item.word] === true) {
            if (typeof item.callback === "function") item.callback({ ok: true, suggestions: [] });
            root._pumpQueue();
            return;
        }
        if (root._wordCache[item.word] !== undefined) {
            if (typeof item.callback === "function") item.callback(root._wordCache[item.word]);
            root._pumpQueue();
            return;
        }

        root._currentQuery = item;
        root._currentStdoutBuf = "";
        watchdogTimer.restart();

        try {
            hunspellProc.write("^" + item.word + "\n");
        } catch (e) {
            console.warn("[SpellService] Error escribiendo a hunspell stdin:", e);
            watchdogTimer.stop();
            root._currentQuery = null;
            root._pumpQueue();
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

        if (!root.available || !hunspellProc.running) {
            if (typeof callback === "function") callback({ ok: true, suggestions: [] });
            return;
        }

        root._queryQueue.push({ word: w, callback: callback });
        root._pumpQueue();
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
                if (!root.available || !hunspellProc.running) {
                    results[word] = { ok: true, suggestions: [] };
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
        command: ["sh", "-c", "mkdir -p \"$(dirname \"" + root.personalDictPath + "\")\" && echo \"" + wordToAdd + "\" >> \"" + root.personalDictPath + "\""]
        running: false
        onExited: {
            root.cacheRevision++;
            // Reiniciar hunspell para que recargue el diccionario personal
            root._updateHunspellProcess();
        }
    }
}
