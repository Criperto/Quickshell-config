pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Qt.labs.folderlistmodel 2.16
import quickshell 1.0
import "."
import "MarkdownParser.js" as MD
import "ImportLogic.js" as ImportLogic

Singleton {
    id: root

    // ── Estado reactivo público ───────────────────────────────────────────
    property var  notes: []
    property bool loading: false
    property string searchQuery: ""
    property var  activeNote: null
    property bool isEditing: false
    property bool _rebuildPending: false
    property bool debug: false

    onIsEditingChanged: {
        if (!isEditing && _rebuildPending) {
            _rebuildPending = false;
            _rebuildNotes();
        }
    }

    function log() {
        if (root.debug) {
            console.log.apply(console, arguments);
        }
    }

    readonly property string notesDir: NotesConfig.resolveNotesDir()

    // Estado de guardado serial: "saved" | "saving" | "dirty" | "error" | "conflict"
    property string saveState: "saved"
    property string saveErrorMessage: ""

    // Cola serial de escrituras pendientes a disco
    property var _saveQueue: []
    property bool _isWriting: false
    property var _currentWriteItem: null
    property int _writeSequenceToken: 0
    property int _currentWriteToken: 0

    // Hash de contenido en disco para detectar cambios externos (P0-5)
    property var _lastContentHash: ({})

    // Mapa de slugs actualmente en proceso de escritura en disco o eco reciente: { [slug]: timestampExpiry }
    property var _writingSlugs: ({})

    // Mapa de última apertura de notas para ordenamiento dinámico: { [slug]: timestampISO }
    property var lastOpenedMap: ({})

    // ── Preferencias y persistencia de estado (T24) ────────────────────────
    readonly property string statePath: Quickshell.env("HOME") + "/.local/state/qs-notes/state.json"
    property string sortBy: "modified" // "modified", "created", "title", "lastOpened"
    property string activeTagFilter: ""

    onSortByChanged: {
        root._persistState();
        rebuildDebounce.restart();
    }

    FileView {
        id: stateFile
        path: root.statePath
        preload: true
        watchChanges: false
        onLoaded: {
            try {
                var s = JSON.parse(text());
                if (typeof s.sortBy === "string") root.sortBy = s.sortBy;
                if (s.lastOpenedMap && typeof s.lastOpenedMap === "object") {
                    root.lastOpenedMap = s.lastOpenedMap;
                }
                if (typeof s.zoom === "number" && s.zoom >= 0.5 && s.zoom <= 3.0) {
                    EditorMetrics.setZoom(s.zoom);
                }
            } catch (e) { /* ignorar parse error */ }
        }
    }

    Timer {
        id: stateDebounceTimer
        interval: 400
        repeat: false
        onTriggered: root._persistState()
    }

    Connections {
        target: EditorMetrics
        function onZoomChanged() {
            stateDebounceTimer.restart();
        }
    }

    Process {
        id: statePersistProc
        running: false
    }

    function _persistState() {
        var payload = JSON.stringify({
            sortBy: root.sortBy,
            lastOpenedMap: root.lastOpenedMap || {},
            zoom: EditorMetrics.zoom
        });
        var escaped = payload.replace(/'/g, "'\\''");
        statePersistProc.command = ["sh", "-c",
            "mkdir -p \"$(dirname '" + root.statePath + "')\" && " +
            "printf '%s' '" + escaped + "' > '" + root.statePath + "'"];
        statePersistProc.running = true;
    }

    // Mapa de borradores recién creados sin tocar: { [slug]: { title, content } }
    property var _drafts: ({})

    // Mapa de escrituras fallidas pendientes de reintento: { [slug]: writeItem }
    property var _failedItems: ({})

    // Mapa de escrituras diferidas por renombrado concurrente: { [slug]: { slug, data, callback } }
    property var _deferredSaves: ({})

    Timer {
        id: writeRetryTimer
        interval: 600
        repeat: false
        onTriggered: root.retryFailedWrites()
    }

    function _isWritingSlug(slug) {
        var s = root._canonSlug(slug);
        if (!s || !root._writingSlugs) return false;
        var expiry = root._writingSlugs[s];
        if (!expiry) return false;
        if (Date.now() < expiry) return true;
        delete root._writingSlugs[s];
        return false;
    }

    function _markWritingSlug(slug, durationMs) {
        var s = root._canonSlug(slug);
        if (!s) return;
        var dur = durationMs || 1500;
        var now = Date.now();
        var map = Object.assign({}, root._writingSlugs);
        map[s] = now + dur;
        root._writingSlugs = map;
        if (root.debug) console.log("[StateDebug:Echo] Marcado slug en escritura activa:", s, "expira en +" + dur + "ms");
    }

    // Slugs en proceso de eliminación para evitar guardar notas que se están borrando (P0-6)
    property var _deletingSlugs: ({})

    signal notesRefreshed()
    signal noteSaved(var note)
    signal noteDeleted(string slug)
    signal imagePasted(string markdownTag)
    signal externalConflictDetected(string slug, string diskContent)
    signal importFinished(var summary)

    // Diccionario interno de notas indexadas por slug canónico para O(1) lookups
    property var _notesDict: ({})

    function _canonSlug(s) {
        if (!s) return "";
        return String(s).trim().toLowerCase();
    }

    // ── Colección de todos los tags únicos normalizados (T25) ─────────────
    readonly property var allTags: {
        var set = {};
        for (var i = 0; i < root.notes.length; i++) {
            var n = root.notes[i];
            if (n && Array.isArray(n.tags)) {
                for (var j = 0; j < n.tags.length; j++) {
                    var t = String(n.tags[j]).trim();
                    if (t) set[t] = (set[t] || 0) + 1;
                }
            }
        }
        var tags = Object.keys(set);
        tags.sort();
        return tags;
    }

    // ── Notas filtradas por búsqueda reactiva normalizada y tags (T25) ────
    readonly property var filteredNotes: {
        var q = (root.searchQuery || "").trim();
        var tagFilter = (root.activeTagFilter || "").trim().toLowerCase();

        var list = root.notes;
        if (tagFilter !== "") {
            list = list.filter(note => {
                if (!note || !Array.isArray(note.tags)) return false;
                return note.tags.some(t => String(t).trim().toLowerCase() === tagFilter);
            });
        }

        if (q === "") return list;

        var tokens = q.split(/\s+/).filter(t => t.length > 0);
        return list.filter(note => {
            var blob = note.searchBlob || MD.normalizeSearchText((note.title || "") + " " + (note.subtitle || "") + " " + (note.body || ""));
            var noteTags = Array.isArray(note.tags) ? note.tags.map(t => String(t).toLowerCase()) : [];

            return tokens.every(tok => {
                if (tok.startsWith("#") && tok.length > 1) {
                    var targetTag = tok.substring(1).toLowerCase();
                    return noteTags.indexOf(targetTag) !== -1;
                }
                var normalizedTok = MD.normalizeSearchText(tok);
                return blob.indexOf(normalizedTok) !== -1;
            });
        });
    }

    // ── Creación garantizada de directorio ────────────────────────────────
    Process {
        id: ensureDirProc
        command: ["mkdir", "-p", root.notesDir]
        running: false
        onExited: {
            if (folderModel.folder !== "file://" + root.notesDir) {
                folderModel.folder = "file://" + root.notesDir;
            }
            if (!fileScannerProc.running) {
                fileScannerProc.running = true;
            }
        }
    }

    // ── Modelo nativo de sistema de archivos para vigilancia de carpeta ───
    FolderListModel {
        id: folderModel
        folder: "file://" + root.notesDir
        nameFilters: ["*.md"]
        showDirs: false
        showDotAndDotDot: false
        sortField: FolderListModel.Time
        sortReversed: true

        onStatusChanged: {
            if (status === FolderListModel.Loading) {
                root.loading = true;
            } else if (status === FolderListModel.Ready) {
                root.loading = false;
                scanDebounceTimer.restart();
            }
        }

        onCountChanged: {
            scanDebounceTimer.restart();
        }
    }

    Timer {
        id: scanDebounceTimer
        interval: 150
        repeat: false
        onTriggered: {
            if (!fileScannerProc.running && root.notesDir) {
                fileScannerProc.command = ["find", root.notesDir, "-type", "f", "-name", "*.md", "!", "-path", "*/.*/*", "-printf", "%P\t%p\t%T@\n"];
                fileScannerProc.running = true;
            }
        }
    }

    // ── Modelo de archivos descubiertos recursivamente (incluye subcarpetas) ─
    ListModel {
        id: filesModel
    }

    property var _discoveredFilesList: []

    Process {
        id: fileScannerProc
        command: ["find", root.notesDir, "-type", "f", "-name", "*.md", "!", "-path", "*/.*/*", "-printf", "%P\t%p\t%T@\n"]
        running: false

        stdout: SplitParser {
            onRead: (line) => {
                var l = line.trim();
                if (!l) return;
                var parts = l.split("\t");
                if (parts.length >= 2) {
                    var fRel = parts[0];
                    var fPath = parts[1];
                    var fSecs = parts.length >= 3 ? parseFloat(parts[2]) : Date.now() / 1000;
                    root._discoveredFilesList.push({
                        fileName: fRel,
                        filePath: fPath,
                        fileModified: new Date(fSecs * 1000)
                    });
                }
            }
        }

        onExited: exitCode => {
            root._reconcileFilesModel();
        }
    }

    function _reconcileFilesModel() {
        var discovered = root._discoveredFilesList;
        root._discoveredFilesList = [];

        var discoveredPaths = {};
        for (var i = 0; i < discovered.length; i++) {
            discoveredPaths[discovered[i].filePath] = discovered[i];
        }

        // 1. Eliminar archivos que ya no existen en disco
        for (var j = filesModel.count - 1; j >= 0; j--) {
            var item = filesModel.get(j);
            if (!discoveredPaths[item.filePath]) {
                var delSlug = root._canonSlug(item.fileName.replace(/\.md$/i, ""));
                for (var dk in root._notesDict) {
                    if (root._canonSlug(dk) === delSlug) {
                        delete root._notesDict[dk];
                    }
                }
                delete root._notesDict[delSlug];
                filesModel.remove(j);
            }
        }

        // 2. Agregar archivos nuevos que no estaban en filesModel
        var currentPaths = {};
        for (var k = 0; k < filesModel.count; k++) {
            currentPaths[filesModel.get(k).filePath] = true;
        }

        for (var p in discoveredPaths) {
            if (!currentPaths[p]) {
                filesModel.append(discoveredPaths[p]);
            }
        }

        rebuildDebounce.restart();
    }

    // ── Instanciador reactivo de FileView por cada archivo descubierto ─────
    Instantiator {
        id: notesInstantiator
        model: filesModel

        delegate: QtObject {
            id: noteDelegate
            required property string fileName
            required property string filePath
            required property date fileModified

            property var reloadDebounce: Timer {
                interval: 80
                repeat: false
                onTriggered: {
                    if (root.debug) console.log("[StateDebug:External] Ejecutando reload() en FileView para:", noteDelegate.fileName);
                    noteFv.reload();
                }
            }

            property var noteFv: FileView {
                path: noteDelegate.filePath
                preload: true
                watchChanges: true
                printErrors: false

                onLoaded: {
                    var slug = root._canonSlug(noteDelegate.fileName.replace(/\.md$/i, ""));
                    if (root._isWritingSlug(slug)) {
                        if (root.debug) console.log("[StateDebug:Echo] onLoaded ignorado por escritura interna activa para:", slug);
                        return;
                    }
                    var content = text();
                    if (root.debug) console.log("[StateDebug:FileView] onLoaded procesando contenido para:", slug, "bytes:", content ? content.length : 0);
                    root._onNoteContentLoaded(noteDelegate.fileName, noteDelegate.filePath, false, noteDelegate.fileModified, content);
                }

                onFileChanged: {
                    var slug = root._canonSlug(noteDelegate.fileName.replace(/\.md$/i, ""));
                    if (root._isWritingSlug(slug)) {
                        if (root.debug) console.log("[StateDebug:Echo] onFileChanged ignorado (eco de guardado propio) para:", slug);
                        return;
                    }
                    if (root.debug) console.log("[StateDebug:External] onFileChanged detectado para:", slug, "- programando reload()");
                    noteDelegate.reloadDebounce.restart();
                }
            }

            Component.onDestruction: {
                var slug = root._canonSlug(fileName.replace(/\.md$/i, ""));
                root._onNoteRemoved(slug);
            }
        }
    }

    // ── Lector / Escritor atómico serial de archivos (P0-7) ───────────────
    FileView {
        id: noteWriter
        atomicWrites: true
        printErrors: true

        onSaved: {
            root._onWriterSaved(root._currentWriteToken);
        }

        onSaveFailed: error => {
            root._onWriterSaveFailed(error, root._currentWriteToken);
        }
    }

    Timer {
        id: writeWatchdogTimer
        interval: 10000
        repeat: false
        onTriggered: {
            if (root._isWriting && root._currentWriteItem) {
                var failedPath = root._currentWriteItem.targetPath;
                console.warn("[NotesService] Watchdog de escritura activado tras 10000ms para:", failedPath);
                root._onWriterSaveFailed("Tiempo de espera agotado al escribir en disco (timeout)", root._currentWriteToken);
            }
        }
    }

    property var _renameQueue: []

    // Proceso seguro de renombrado atómico con Process (P0-3)
    Process {
        id: renameProc
        property string pendingOldSlug: ""
        property string pendingNewSlug: ""
        property string pendingNewTitle: ""
        property var pendingCallback: null

        onExited: exitCode => {
            var oldS = root._canonSlug(renameProc.pendingOldSlug);
            var newS = root._canonSlug(renameProc.pendingNewSlug);
            var newT = renameProc.pendingNewTitle;
            var cb = renameProc.pendingCallback;
            renameProc.pendingOldSlug = "";
            renameProc.pendingNewSlug = "";
            renameProc.pendingNewTitle = "";
            renameProc.pendingCallback = null;

            if (exitCode === 0) {
                root.log("[NotesService - renameNote] Renombrado exitoso:", oldS, "->", newS);
                var existing = root._notesDict[oldS];
                if (existing) {
                    delete root._notesDict[oldS];
                    delete root._lastContentHash[oldS];
                    existing.id = newS;
                    existing.slug = newS;
                    var slash = existing.filePath ? existing.filePath.lastIndexOf("/") : -1;
                    var dir = slash !== -1 ? existing.filePath.substring(0, slash) : root.notesDir;
                    var baseFname = (newS.indexOf("/") !== -1 ? newS.substring(newS.lastIndexOf("/") + 1) : newS) + ".md";
                    existing.fileName = baseFname;
                    existing.filePath = dir + "/" + baseFname;
                    if (newT) existing.title = newT;
                    root._notesDict[newS] = existing;
                }
                if (root.activeNote && (root._canonSlug(root.activeNote.slug) === oldS || root._canonSlug(root.activeNote.id) === oldS)) {
                    if (existing) root.activeNote = existing;
                }
                if (!fileScannerProc.running) {
                    fileScannerProc.running = true;
                }
                root._rebuildNotes();
                if (typeof cb === "function") cb(newS, true);
            } else {
                console.warn("[NotesService - renameNote] Error al renombrar con mv código:", exitCode);
                if (typeof cb === "function") cb(oldS, false);
            }

            var defItem = (root._deferredSaves && (root._deferredSaves[oldS] || root._deferredSaves[newS]));
            if (defItem) {
                var defSavesCopy = Object.assign({}, root._deferredSaves);
                delete defSavesCopy[oldS];
                delete defSavesCopy[newS];
                root._deferredSaves = defSavesCopy;
                var destSlug = (exitCode === 0) ? newS : oldS;
                root.queueSave(destSlug, defItem.data, defItem.callback);
            }

            if (root._renameQueue && root._renameQueue.length > 0) {
                var nextRename = root._renameQueue.shift();
                root.renameNote(nextRename.oldSlug, nextRename.newTitle, nextRename.callback);
            }
        }
    }

    // Proceso seguro de eliminación a papelera (P0-6)
    Process {
        id: trashProc
        property string pendingSlug: ""
        property string pendingPath: ""

        onExited: exitCode => {
            var slug = root._canonSlug(trashProc.pendingSlug);
            var path = trashProc.pendingPath;
            trashProc.pendingSlug = "";
            trashProc.pendingPath = "";

            if (exitCode === 0) {
                root.log("[NotesService - deleteNote] gio trash exitoso para:", slug);
                root._finalizeDeletion(slug);
            } else {
                root.log("[NotesService - deleteNote] gio trash falló, usando fallback local a .trash/");
                var ts = Date.now();
                var safeSlug = slug.replace(/\//g, "_");
                var trashDir = root.notesDir + "/.trash";
                var fallbackDest = trashDir + "/" + safeSlug + "_" + ts + ".md";
                fallbackTrashProc.pendingSlug = slug;
                fallbackTrashProc.command = ["bash", "-c", 'mkdir -p "$1" && mv -n -- "$2" "$3"', "_", trashDir, path, fallbackDest];
                fallbackTrashProc.running = true;
            }
        }
    }

    Process {
        id: fallbackTrashProc
        property string pendingSlug: ""
        onExited: exitCode => {
            var slug = root._canonSlug(fallbackTrashProc.pendingSlug);
            fallbackTrashProc.pendingSlug = "";
            if (exitCode === 0) {
                root._finalizeDeletion(slug);
            } else {
                console.error("[NotesService] Falló el borrado de respaldo de la nota:", slug);
                delete root._deletingSlugs[slug];
                root._rebuildNotes();
            }
        }
    }

    // ── Subproceso directo de captura de imagen del portapapeles ──────────
    Process {
        id: pasteImgProc
        property var pendingCallback: null
        property string savedRelTag: ""
        running: false

        stdout: SplitParser {
            onRead: (line) => {
                var l = line.trim();
                if (l !== "") {
                    pasteImgProc.savedRelTag = l;
                }
            }
        }

        onExited: exitCode => {
            var tag = pasteImgProc.savedRelTag;
            if (exitCode === 0 && tag !== "") {
                root.imagePasted(tag);
                if (typeof pasteImgProc.pendingCallback === "function") {
                    pasteImgProc.pendingCallback(tag, null);
                    pasteImgProc.pendingCallback = null;
                }
            } else {
                root.log("[NotesService] No se encontró imagen en portapapeles o error (wl-paste código " + exitCode + ")");
                if (typeof pasteImgProc.pendingCallback === "function") {
                    pasteImgProc.pendingCallback(null, "no_image");
                    pasteImgProc.pendingCallback = null;
                }
            }
            pasteImgProc.savedRelTag = "";
        }

        Component.onDestruction: {
            running = false;
        }
    }

    function _contentHash(str) {
        if (!str) return "0";
        if (typeof Qt !== "undefined" && typeof Qt.md5 === "function") {
            return Qt.md5(str);
        }
        var h1 = 0xdeadbeef, h2 = 0x41c6ce57;
        for (var i = 0; i < str.length; i++) {
            var ch = str.charCodeAt(i);
            h1 = Math.imul(h1 ^ ch, 2654435761);
            h2 = Math.imul(h2 ^ ch, 1597334677);
        }
        h1 = Math.imul(h1 ^ (h1 >>> 16), 2246822507) ^ Math.imul(h2 ^ (h2 >>> 13), 3266489909);
        h2 = Math.imul(h2 ^ (h2 >>> 16), 2246822507) ^ Math.imul(h1 ^ (h1 >>> 13), 3266489909);
        return (4294967296 * (2097151 & h2) + (h1 >>> 0)).toString(16);
    }

    // ── Manejo interno de eventos de archivo (P0-5) ────────────────────────
    function _onNoteContentLoaded(fileName, filePath, fileIsDir, fileModified, content) {
        if (!fileName) return;
        var slug = root._canonSlug(fileName.replace(/\.md$/i, ""));
        if (root._deletingSlugs[slug]) return;

        var contentHash = _contentHash(content);
        var lastKnownHash = root._lastContentHash[slug];

        if (root.debug) console.log("[StateDebug:ContentLoaded] slug:", slug, "hash:", contentHash, "lastKnown:", lastKnownHash);

        // Si ya conocemos el hash y coincide con lo que ya guardamos, es eco y no hacemos nada
        if (lastKnownHash !== undefined && contentHash === lastKnownHash) {
            if (root.debug) console.log("[StateDebug:Echo] Hash idéntico al último guardado, ignorando recarga para:", slug);
            return;
        }

        var parsed = MD.parseNote(fileName, filePath, fileIsDir, content);
        parsed.slug = slug;
        parsed.id = slug;
        if (fileModified) {
            var mIso = (fileModified instanceof Date) ? fileModified.toISOString().replace("T", " ").substring(0, 19) : (typeof fileModified === "string" ? fileModified : new Date(fileModified).toISOString().replace("T", " ").substring(0, 19));
            parsed.fileModified = mIso;
            if (!parsed.modified) {
                parsed.modified = mIso;
            }
        }
        root._notesDict[slug] = parsed;
        root._lastContentHash[slug] = contentHash;

        if (root.activeNote && (root._canonSlug(root.activeNote.slug) === slug || root._canonSlug(root.activeNote.id) === slug)) {
            if (root.isEditing) {
                if (root.saveState === "dirty") {
                    if (root.debug) console.warn("[StateDebug:Conflict] Conflicto externo detectado en nota abierta con cambios locales:", slug);
                    root.saveState = "conflict";
                    root.externalConflictDetected(slug, content);
                } else {
                    if (root.debug) console.log("[StateDebug:External] Actualizando activeNote con cambio externo (sin cambios locales):", slug);
                    root.activeNote = parsed;
                }
            } else {
                root.activeNote = parsed;
            }
        }

        rebuildDebounce.restart();
    }

    function _onNoteRemoved(slug) {
        if (!slug) return;
        var cs = root._canonSlug(slug);
        root.log("[NotesService] Archivo removido detectado:", cs);
        for (var k in root._notesDict) {
            if (root._canonSlug(k) === cs) {
                delete root._notesDict[k];
            }
        }
        delete root._notesDict[cs];
        rebuildDebounce.restart();
    }

    Timer {
        id: rebuildDebounce
        interval: 35
        repeat: false
        onTriggered: {
            if (root.isEditing) {
                root._rebuildPending = true;
            } else {
                root._rebuildNotes();
            }
        }
    }

    function _rebuildNotes() {
        var arr = [];
        var seenSlugs = {};
        for (var k in root._notesDict) {
            var cs = root._canonSlug(k);
            if (root._deletingSlugs && root._deletingSlugs[cs]) continue;
            if (seenSlugs[cs]) continue;
            seenSlugs[cs] = true;
            arr.push(root._notesDict[k]);
        }

        // Ordenar: fijadas primero, luego según root.sortBy (T24)
        arr.sort(function(a, b) {
            if (a.pinned !== b.pinned) return a.pinned ? -1 : 1;
            if (root.sortBy === "title") {
                var tA = (a.title || "").toLowerCase();
                var tB = (b.title || "").toLowerCase();
                return tA.localeCompare(tB);
            } else if (root.sortBy === "created") {
                var cA = a.created || a.fileModified || "";
                var cB = b.created || b.fileModified || "";
                return String(cB).localeCompare(String(cA));
            } else if (root.sortBy === "lastOpened") {
                var slugA = root._canonSlug(a.slug || a.id);
                var slugB = root._canonSlug(b.slug || b.id);
                var openA = (root.lastOpenedMap && root.lastOpenedMap[slugA]) || a.lastOpened || "";
                var openB = (root.lastOpenedMap && root.lastOpenedMap[slugB]) || b.lastOpened || "";
                return String(openB).localeCompare(String(openA));
            } else { // "modified" por defecto
                var mA = a.fileModified || a.modified || a.created || "";
                var mB = b.fileModified || b.modified || b.created || "";
                return String(mB).localeCompare(String(mA));
            }
        });

        root.notes = arr;
        root.loading = false;
        if (root.debug) console.log("[StateDebug:Grid] Lista de notas reconstruida en memoria (total:", arr.length, ")");
        // Abrir importación pendiente de un solo archivo (F5): solo en grilla,
        // nunca sacando al usuario del editor
        if (root._pendingImportOpen !== "" && !root.isEditing) {
            var ps = root._pendingImportOpen;
            var found = root._notesDict[ps] || null;
            if (found) {
                root._pendingImportOpen = "";
                root.openNote(found);
            }
        }
        root.notesRefreshed();
    }

    // ── Métodos públicos CRUD ─────────────────────────────────────────────
    function refresh() {
        root.log("[NotesService - refresh] Refrescando directorio de notas:", root.notesDir);
        folderModel.folder = "";
        folderModel.folder = "file://" + root.notesDir;
        if (!fileScannerProc.running) {
            fileScannerProc.running = true;
        }
    }

    // ── Generación de slug único garantizado sin colisiones (P0-2) ───────
    function _uniqueSlug(base, excludeId) {
        var slug = root._canonSlug(base) || "nota";
        var excludeCanon = root._canonSlug(excludeId);
        if (root._notesDict[slug] && slug !== excludeCanon) {
            var counter = 2;
            while (root._notesDict[slug + "_" + counter] && (slug + "_" + counter) !== excludeCanon) {
                counter++;
            }
            return slug + "_" + counter;
        }
        return slug;
    }

    // ── Cola serial de escritura a disco (P0-7) ───────────────────────────
    function _enqueueWrite(item) {
        if (!item) return;

        // Si ya hay una escritura pendiente para la misma nota en la cola, actualizarla con el contenido más reciente
        var found = false;
        for (var i = 0; i < root._saveQueue.length; i++) {
            if (root._saveQueue[i].slug === item.slug) {
                var prevCb = root._saveQueue[i].callback;
                var newCb = item.callback;
                root._saveQueue[i] = item;
                if (typeof prevCb === "function" || typeof newCb === "function") {
                    root._saveQueue[i].callback = function(saved) {
                        if (typeof prevCb === "function") prevCb(saved);
                        if (typeof newCb === "function") newCb(saved);
                    };
                }
                found = true;
                break;
            }
        }
        if (!found) {
            root._saveQueue.push(item);
        }

        if (!root._isWriting) {
            root._processNextWrite();
        }
    }

    function _processNextWrite() {
        if (root._saveQueue.length === 0) {
            root._isWriting = false;
            root._currentWriteItem = null;
            root._currentWriteToken = 0;
            writeWatchdogTimer.stop();
            if (root.saveState === "saving") {
                root.saveState = "saved";
                if (root.debug) console.log("[StateDebug:Save] saveState -> saved (cola de escrituras vacía)");
            }
            return;
        }

        root._isWriting = true;
        root.saveState = "saving";
        root._currentWriteItem = root._saveQueue.shift();
        root._writeSequenceToken++;
        var writeToken = root._writeSequenceToken;
        root._currentWriteToken = writeToken;
        root._currentWriteItem.token = writeToken;

        var targetSlug = root._currentWriteItem.slug;
        var serialized = root._currentWriteItem.serialized;
        var targetPath = root._currentWriteItem.targetPath;

        root._markWritingSlug(targetSlug, 2000);
        root._lastContentHash[targetSlug] = _contentHash(serialized);

        if (root.debug) console.log("[StateDebug:Save] saveState -> saving (token: " + writeToken + ") para:", targetSlug, "ruta:", targetPath);

        // Si noteWriter ya tiene exactamente este archivo y contenido idéntico,
        // FileView no emitirá onSaved. Completamos inmediatamente para no bloquear la cola.
        if (noteWriter.path === targetPath && typeof noteWriter.text === "function" && noteWriter.text() === serialized) {
            if (root.debug) console.log("[StateDebug:Save] Contenido idéntico ya presente en FileView para:", targetPath, "- completando inmediato");
            Qt.callLater(() => {
                root._onWriterSaved(writeToken);
            });
            return;
        }

        writeWatchdogTimer.restart();
        noteWriter.path = targetPath;
        noteWriter.setText(serialized);
    }

    function _onWriterSaved(token) {
        if (token !== undefined && token !== 0 && token !== root._currentWriteToken) {
            root.log("[NotesService] Ignorando onSaved con token obsoleto:", token, "actual:", root._currentWriteToken);
            return;
        }
        writeWatchdogTimer.stop();
        var item = root._currentWriteItem;
        if (root.debug) console.log("[StateDebug:Save] Escritura completada exitosamente:", item ? item.targetPath : "");
        if (item) {
            root._markWritingSlug(item.slug, 1200);
            root._lastContentHash[item.slug] = _contentHash(item.serialized);
            if (root._failedItems && root._failedItems[item.slug]) {
                var failedCopy = Object.assign({}, root._failedItems);
                delete failedCopy[item.slug];
                root._failedItems = failedCopy;
            }
            try {
                if (typeof item.callback === "function") {
                    item.callback(item.parsed);
                }
                root.noteSaved(item.parsed);
            } catch (err) {
                console.error("[NotesService] Error en callback tras guardar:", err);
            }
        }
        var hasFailed = root._failedItems && Object.keys(root._failedItems).length > 0;
        if (root._saveQueue.length === 0) {
            if (!hasFailed) {
                root.saveState = "saved";
                root.saveErrorMessage = "";
                if (root.debug) console.log("[StateDebug:Save] saveState -> saved para slug:", item ? item.slug : "");
            } else {
                root.saveState = "error";
            }
        }
        _processNextWrite();
    }

    function _onWriterSaveFailed(error, token) {
        if (token !== undefined && token !== 0 && token !== root._currentWriteToken) {
            root.log("[NotesService] Ignorando onSaveFailed con token obsoleto:", token, "actual:", root._currentWriteToken);
            return;
        }
        writeWatchdogTimer.stop();
        var item = root._currentWriteItem;
        console.error("[StateDebug:Save] saveState -> error al guardar archivo en disco:", item ? item.targetPath : "", "error:", error);
        root.saveState = "error";
        root.saveErrorMessage = "Error al guardar: " + error;
        if (item) {
            root._markWritingSlug(item.slug, 100);
            item.retryCount = (item.retryCount || 0) + 1;
            var failedMap = Object.assign({}, root._failedItems);
            failedMap[item.slug] = item;
            root._failedItems = failedMap;

            if (item.retryCount <= 3) {
                writeRetryTimer.interval = Math.min(2500, 500 * item.retryCount);
                writeRetryTimer.restart();
            }

            if (typeof item.callback === "function") {
                try {
                    item.callback(null, error);
                } catch (err) {
                    console.error("[NotesService] Error en callback tras fallo:", err);
                }
            }
        }
        _processNextWrite();
    }

    function retryFailedWrites() {
        if (!root._failedItems) return;
        var keys = Object.keys(root._failedItems);
        if (keys.length === 0) return;
        var failedCopy = Object.assign({}, root._failedItems);
        for (var i = 0; i < keys.length; i++) {
            var slug = keys[i];
            var it = failedCopy[slug];
            delete failedCopy[slug];
            if (it) {
                root._saveQueue.push(it);
            }
        }
        root._failedItems = failedCopy;
        _processNextWrite();
    }

    function saveNote(noteData, callback) {
        if (!noteData) return;
        var slug = root._canonSlug(noteData.slug || noteData.id || "nota");
        if (root._deletingSlugs[slug]) {
            root.log("[NotesService - saveNote] Ignorando guardado para nota en eliminación:", slug);
            return;
        }

        var isFolder = !!noteData.isFolderNote;
        var targetPath = noteData.filePath;
        var fileName = noteData.fileName;

        if (!targetPath) {
            slug = _uniqueSlug(slug, null);
            fileName = slug + ".md";
            targetPath = root.notesDir + "/" + fileName;
            noteData.slug = slug;
            noteData.id = slug;
            noteData.fileName = fileName;
            noteData.filePath = targetPath;
        }

        var body = (noteData.body !== undefined && noteData.body !== null) ? noteData.body : (noteData.content || "");
        var serialized = MD.serializeNote(noteData, body);

        var parsed = MD.parseNote(fileName, targetPath, isFolder, serialized);
        parsed.slug = slug;
        parsed.id = slug;
        var nowStr = new Date().toISOString().replace("T", " ").substring(0, 19);
        parsed.fileModified = nowStr;
        if (!parsed.modified) parsed.modified = nowStr;

        // Pre-registrar hash y marcar escritura activa para evitar ecos en FileView
        root._markWritingSlug(slug, 2000);
        root._lastContentHash[slug] = _contentHash(serialized);

        for (var k in root._notesDict) {
            if (root._canonSlug(k) === slug && k !== slug) {
                delete root._notesDict[k];
            }
        }
        root._notesDict[slug] = parsed;

        if (root.activeNote && (root._canonSlug(root.activeNote.slug) === slug || root._canonSlug(root.activeNote.id) === slug)) {
            Object.assign(root.activeNote, parsed);
        }

        if (root.isEditing) {
            root._rebuildPending = true;
        } else {
            root._rebuildNotes();
        }

        if (root.debug) console.log("[StateDebug:Save] saveNote encolando:", targetPath, "hash:", root._lastContentHash[slug]);
        _enqueueWrite({
            slug: slug,
            targetPath: targetPath,
            serialized: serialized,
            parsed: parsed,
            callback: function(savedParsed) {
                if (!fileScannerProc.running) {
                    fileScannerProc.running = true;
                }
                if (typeof callback === "function") callback(savedParsed);
            }
        });
    }

    // ── Guardado en cola en segundo plano con persistencia garantizada ────
    property var _pendingSave: null
    property string _pendingSlug: ""
    property var _pendingCallback: null

    Timer {
        id: saveDebounceTimer
        interval: 200
        repeat: false
        onTriggered: root.flushPendingSave()
    }

    function queueSave(slug, data, callback) {
        var canon = root._canonSlug(slug);
        if (!canon || !data || root._deletingSlugs[canon]) return;
        if (renameProc.running && (renameProc.pendingOldSlug === canon || renameProc.pendingNewSlug === canon)) {
            var defCopy = Object.assign({}, root._deferredSaves);
            defCopy[canon] = { slug: slug, data: data, callback: callback };
            root._deferredSaves = defCopy;
            return;
        }
        var existing = root._notesDict[canon] || root.activeNote || {};
        var updated = Object.assign({}, existing, data);
        updated.slug = canon;
        updated.id = canon;

        if (data.title !== undefined) updated.title = data.title;
        if (data.subtitle !== undefined) updated.subtitle = data.subtitle;
        if (data.content !== undefined) {
            updated.content = data.content;
            updated.body = data.content;
            updated.preview = MD.getCleanPreview(data.content);
        }
        if (data.pinned !== undefined) updated.pinned = data.pinned;
        updated.modified = new Date().toISOString().replace("T", " ").substring(0, 19);

        if (root._drafts && root._drafts[canon]) {
            var draftInfo = root._drafts[canon];
            var curT = (data.title !== undefined ? data.title : updated.title || "").trim();
            var curB = (data.content !== undefined ? data.content : updated.content || "").trim();
            if (curT !== (draftInfo.title || "").trim() || curB !== (draftInfo.content || "").trim()) {
                root.clearDraft(canon);
            }
        }

        for (var k in root._notesDict) {
            if (root._canonSlug(k) === canon && k !== canon) {
                delete root._notesDict[k];
            }
        }
        root._notesDict[canon] = updated;

        if (root.activeNote && (root._canonSlug(root.activeNote.slug) === canon || root._canonSlug(root.activeNote.id) === canon)) {
            Object.assign(root.activeNote, updated);
        }

        if (root.saveState !== "saving") {
            root.saveState = "dirty";
        }
        if (root.debug) console.log("[StateDebug:Save] queueSave -> saveState dirty para:", canon);

        root._pendingSlug = canon;
        root._pendingSave = updated;
        if (typeof callback === "function") root._pendingCallback = callback;
        saveDebounceTimer.restart();
    }

    function flushPendingSave() {
        saveDebounceTimer.stop();
        if (!root._pendingSave || !root._pendingSlug) return;
        var toSave = root._pendingSave;
        var cb = root._pendingCallback;
        root._pendingSave = null;
        root._pendingSlug = "";
        root._pendingCallback = null;

        if (root.debug) console.log("[StateDebug:Save] flushPendingSave ejecutando saveNote para:", toSave.slug);
        root.saveNote(toSave, cb);
    }

    function renameNote(oldSlug, newTitle, callback) {
        var oldCanon = root._canonSlug(oldSlug);
        if (!oldCanon) {
            if (typeof callback === "function") callback(oldSlug);
            return;
        }

        root.flushPendingSave();

        if (renameProc.running) {
            root._renameQueue.push({ oldSlug: oldSlug, newTitle: newTitle, callback: callback });
            return;
        }

        var subfolder = oldCanon.indexOf("/") !== -1 ? oldCanon.substring(0, oldCanon.lastIndexOf("/") + 1) : "";
        var baseTitle = newTitle.indexOf("/") !== -1 ? newTitle.substring(newTitle.lastIndexOf("/") + 1) : newTitle;
        var titleSlug = MD.slugify(baseTitle);
        var baseTargetSlug = _uniqueSlug(titleSlug, oldCanon.substring(subfolder.length));
        var targetSlug = subfolder + baseTargetSlug;

        if (targetSlug === oldCanon) {
            var existingNote = root._notesDict[oldCanon];
            if (existingNote) {
                existingNote.title = newTitle;
                root.saveNote(existingNote, callback);
            } else if (typeof callback === "function") {
                callback(oldSlug);
            }
            return;
        }

        var existingNote = root._notesDict[oldCanon];
        var parentDir = root.notesDir;
        if (existingNote && existingNote.filePath) {
            var lastSlash = existingNote.filePath.lastIndexOf("/");
            if (lastSlash !== -1) {
                parentDir = existingNote.filePath.substring(0, lastSlash);
            }
        }
        var oldPath = (existingNote && existingNote.filePath) ? existingNote.filePath : (root.notesDir + "/" + oldCanon + ".md");
        var newFileName = (targetSlug.indexOf("/") !== -1 ? targetSlug.substring(targetSlug.lastIndexOf("/") + 1) : targetSlug) + ".md";
        var newPath = parentDir + "/" + newFileName;

        renameProc.pendingOldSlug = oldCanon;
        renameProc.pendingNewSlug = targetSlug;
        renameProc.pendingNewTitle = newTitle;
        renameProc.pendingCallback = callback;
        renameProc.command = ["sh", "-c", '[ ! -e "$2" ] && mv -- "$1" "$2"', "_", oldPath, newPath];
        renameProc.running = true;
    }

    function getNote(slug) {
        if (!slug) return null;
        var cs = root._canonSlug(slug);
        return root._notesDict[cs] || null;
    }

    function createNote(type, initialTitle) {
        var t = type || NotesConfig.defaultNoteType || "text";
        var defaultListTitle = (typeof I18n !== "undefined" && typeof I18n.t === "function") ? I18n.t("notes.new_checklist", "Nueva lista de tareas") : "Nueva lista de tareas";
        var defaultTextTitle = (typeof I18n !== "undefined" && typeof I18n.t === "function") ? I18n.t("notes.new_note", "Nueva nota") : "Nueva nota";
        var title = initialTitle || (t === "list" ? defaultListTitle : defaultTextTitle);
        var subtitle = "";
        var content = t === "list"
            ? "- [ ] " + ((typeof I18n !== "undefined" && typeof I18n.t === "function") ? I18n.t("notes.task1", "Primera tarea") : "Primera tarea")
              + "\n- [ ] " + ((typeof I18n !== "undefined" && typeof I18n.t === "function") ? I18n.t("notes.task2", "Segunda tarea") : "Segunda tarea")
              + "\n- [ ] " + ((typeof I18n !== "undefined" && typeof I18n.t === "function") ? I18n.t("notes.task3", "Tercera tarea") : "Tercera tarea")
            : "";

        var baseSlug = MD.slugify(title);
        var slug = _uniqueSlug(baseSlug, null);
        var cs = root._canonSlug(slug);
        if (root._deletingSlugs[cs]) delete root._deletingSlugs[cs];
        if (root._deletingSlugs[slug]) delete root._deletingSlugs[slug];

        var targetFile = root.notesDir + "/" + slug + ".md";
        root.log("[NotesService - createNote] Creando nueva nota tipo:", t, "slug:", slug, "ruta:", targetFile);

        var nowStr = new Date().toISOString().replace("T", " ").substring(0, 19);
        var noteObj = {
            "id": slug,
            "slug": slug,
            "fileName": slug + ".md",
            "filePath": targetFile,
            "baseFolder": root.notesDir,
            "isFolderNote": false,
            "title": title,
            "subtitle": subtitle,
            "type": t,
            "pinned": false,
            "created": nowStr,
            "modified": nowStr,
            "content": content,
            "body": content
        };

        var draftsCopy = Object.assign({}, root._drafts);
        draftsCopy[cs] = { title: title, content: content };
        root._drafts = draftsCopy;

        saveNote(noteObj, function(saved) {
            root.log("[NotesService - createNote] Nota persistida, abriendo editor para:", slug);
            openNote(saved || noteObj);
        });
    }

    function isUntouchedDraft(slug) {
        var cs = root._canonSlug(slug);
        if (!cs || !root._drafts || !root._drafts[cs]) return false;
        var draft = root._drafts[cs];
        var current = root.getNote(cs);
        if (!current) return false;
        var curTitle = (current.title || "").trim();
        var curBody = (current.content || current.body || "").trim();
        var draftTitle = (draft.title || "").trim();
        var draftBody = (draft.content || "").trim();
        return (curTitle === draftTitle && curBody === draftBody);
    }

    function clearDraft(slug) {
        var cs = root._canonSlug(slug);
        if (cs && root._drafts && root._drafts[cs]) {
            var draftsCopy = Object.assign({}, root._drafts);
            delete draftsCopy[cs];
            root._drafts = draftsCopy;
        }
    }

    function deleteNote(slug) {
        var canon = root._canonSlug(slug);
        if (!canon) return;
        root.log("[NotesService - deleteNote] Solicitud para borrar nota slug:", canon);

        root._deletingSlugs[canon] = true;
        if (root._pendingSlug === canon || root._canonSlug(root._pendingSlug) === canon) {
            root._pendingSave = null;
            root._pendingSlug = "";
            root._pendingCallback = null;
            saveDebounceTimer.stop();
        }

        if (root.activeNote && (root._canonSlug(root.activeNote.slug) === canon || root._canonSlug(root.activeNote.id) === canon)) {
            root.log("[NotesService - deleteNote] Cerrando editor antes de borrar");
            root.activeNote = null;
            root.isEditing = false;
        }

        var note = root._notesDict[canon];
        if (!note) {
            for (var k in root._notesDict) {
                if (root._canonSlug(k) === canon || root._canonSlug(root._notesDict[k].id) === canon || root._canonSlug(root._notesDict[k].slug) === canon) {
                    note = root._notesDict[k];
                    break;
                }
            }
        }

        for (var key in root._notesDict) {
            if (root._canonSlug(key) === canon) {
                delete root._notesDict[key];
            }
        }
        delete root._notesDict[canon];
        root._rebuildNotes();

        if (!note) {
            for (var m = 0; m < filesModel.count; m++) {
                var it = filesModel.get(m);
                if (root._canonSlug(it.fileName.replace(/\.md$/i, "")) === canon) {
                    note = { filePath: it.filePath, isFolderNote: false };
                    break;
                }
            }
        }

        if (!note) {
            return;
        }

        var targetPath = note.isFolderNote ? note.baseFolder : note.filePath;
        root.log("[NotesService - deleteNote] Eliminando archivo a papelera:", targetPath);

        trashProc.pendingSlug = canon;
        trashProc.pendingPath = targetPath;
        trashProc.command = ["gio", "trash", targetPath];
        trashProc.running = true;
    }

    function markPendingDelete(slug) {
        var canon = root._canonSlug(slug);
        if (!canon) return;
        root._deletingSlugs[canon] = true;
        for (var k in root._notesDict) {
            if (root._canonSlug(k) === canon) {
                root._deletingSlugs[k] = true;
            }
        }
        root._rebuildNotes();
    }

    function cancelPendingDelete(slug) {
        var canon = root._canonSlug(slug);
        if (!canon) return;
        delete root._deletingSlugs[canon];
        for (var k in root._deletingSlugs) {
            if (root._canonSlug(k) === canon) {
                delete root._deletingSlugs[k];
            }
        }
        root._rebuildNotes();
    }

    function isPendingDelete(slug) {
        var canon = root._canonSlug(slug);
        return !!(canon && root._deletingSlugs && root._deletingSlugs[canon]);
    }

    function _finalizeDeletion(slug) {
        var canon = root._canonSlug(slug);
        for (var k in root._notesDict) {
            if (root._canonSlug(k) === canon) {
                delete root._notesDict[k];
            }
        }
        delete root._notesDict[canon];
        delete root._deletingSlugs[canon];
        for (var d in root._deletingSlugs) {
            if (root._canonSlug(d) === canon) {
                delete root._deletingSlugs[d];
            }
        }
        delete root._lastContentHash[canon];

        for (var j = filesModel.count - 1; j >= 0; j--) {
            var item = filesModel.get(j);
            if (root._canonSlug(item.fileName.replace(/\.md$/i, "")) === canon) {
                filesModel.remove(j);
            }
        }

        root._rebuildNotes();
        root.noteDeleted(canon);
        if (!fileScannerProc.running) {
            fileScannerProc.running = true;
        }
        root.log("[NotesService - deleteNote] Nota eliminada con éxito:", canon);
    }

    function prepareToQuit() {
        flushPendingSave();
        if (trashProc.running && trashProc.pendingPath) {
            Quickshell.execDetached(["gio", "trash", trashProc.pendingPath]);
        }
        if (noteWriter.waitForJob) {
            noteWriter.waitForJob();
        }
    }

    function togglePin(note) {
        if (!note) return;
        root.log("[NotesService - togglePin] Alternando pin para:", note.slug, "nuevo estado:", !note.pinned);
        var updated = Object.assign({}, note, {
            pinned: !note.pinned,
            body: note.content || note.body || ""
        });
        saveNote(updated);
    }

    function pasteImage(slug, callback) {
        if (pasteImgProc.running) {
            if (typeof callback === "function") callback(null, "busy");
            return;
        }
        if (!slug) {
            if (typeof callback === "function") callback(null, "invalid_slug");
            return;
        }

        var canon = root._canonSlug(slug);
        var note = root._notesDict[canon];
        var baseDir = (note && note.baseFolder) ? note.baseFolder : root.notesDir;
        var safeSlug = canon.replace(/\//g, "_");
        var assetsDir = baseDir + "/assets/" + safeSlug;
        var baseName = "img_clip_" + Date.now();
        var relPrefix = "assets/" + safeSlug + "/";

        pasteImgProc.pendingCallback = callback || null;
        pasteImgProc.savedRelTag = "";
        pasteImgProc.command = [
            "bash", "-c",
            'MIME=$(wl-paste -l 2>/dev/null | grep -m1 "^image/" || true); ' +
            'if [ -n "$MIME" ]; then ' +
            '  EXT="png"; ' +
            '  case "$MIME" in ' +
            '    image/jpeg|image/jpg) EXT="jpg" ;; ' +
            '    image/webp) EXT="webp" ;; ' +
            '    image/gif) EXT="gif" ;; ' +
            '    image/svg+xml) EXT="svg" ;; ' +
            '    image/bmp) EXT="bmp" ;; ' +
            '  esac; ' +
            '  mkdir -p "$1"; ' +
            '  IMG="$1/$2.$EXT"; ' +
            '  (wl-paste -t "$MIME" > "$IMG.tmp" 2>/dev/null || wl-paste > "$IMG.tmp") && [ -s "$IMG.tmp" ] && mv "$IMG.tmp" "$IMG" && echo "$3$2.$EXT" || { rm -f "$IMG.tmp"; exit 1; }; ' +
            'else ' +
            '  exit 1; ' +
            'fi',
            "_", assetsDir, baseName, relPrefix
        ];
        pasteImgProc.running = true;
    }

    // ── Importación de .md arrastrados (F5) ────────────────────────────────
    // Un archivo por vez, con argv (sin shell): stat → cp/mv -n → stat verify.
    property var _importQueue: []
    property bool _importRunning: false
    property var _importOutcomes: []
    property var _importKnownNames: ({})
    property string _pendingImportOpen: ""

    Process {
        id: importStatProc
        property string pendingStage: "check" // "check" | "verify"
        property string pendingSrc: ""
        property string pendingDst: ""
        property string pendingMode: "copy"
        property int pendingSrcSize: 0
        property string outText: ""
        running: false
        stdout: SplitParser {
            onRead: (line) => { importStatProc.outText += line + "\n"; }
        }
        onExited: exitCode => root._onImportStatDone(exitCode)
        Component.onDestruction: { running = false; }
    }

    Process {
        id: importFileProc
        property string pendingSrc: ""
        property string pendingDst: ""
        property string pendingMode: "copy"
        property int pendingSrcSize: 0
        running: false
        onExited: exitCode => root._onImportFileDone(exitCode)
        Component.onDestruction: { running = false; }
    }

    function importDroppedUrls(urls) {
        if (!urls) return;
        var mode = (typeof NotesConfig !== "undefined" && typeof NotesConfig.effectiveImportMode === "function")
            ? NotesConfig.effectiveImportMode() : "copy";
        var pushed = 0;
        for (var i = 0; i < urls.length; i++) {
            var u = urls[i];
            var raw = (u && typeof u.toString === "function") ? u.toString() : String(u);
            var local = ImportLogic.decodeDropUrl(raw);
            if (!local) continue;
            // F5: solo .md exacto (el watcher solo descubre *.md; F6 suma .txt)
            if (ImportLogic.getExtension(local) !== "md") continue;
            root._importQueue.push({ src: local, mode: mode });
            pushed++;
        }
        if (pushed > 0 && !root._importRunning) {
            root._importRunning = true;
            root._processNextImport();
        }
    }

    function _importExistingLower() {
        var arr = [];
        for (var i = 0; i < filesModel.count; i++) {
            var it = filesModel.get(i);
            if (it && it.fileName) arr.push(String(it.fileName).toLowerCase());
        }
        for (var k in root._importKnownNames) arr.push(k);
        return arr;
    }

    function _processNextImport() {
        if (root._importQueue.length === 0) {
            root._finishImport();
            return;
        }
        var item = root._importQueue.shift();
        var src = item.src;
        // Ya está dentro de la carpeta: no copiar ni mover, solo abrir (en grilla)
        if (ImportLogic.isInsideDir(src, root.notesDir)) {
            var slug = root._canonSlug(ImportLogic.baseName(src).replace(/\.md$/i, ""));
            var known = root.getNote(slug);
            var opened = false;
            if (!root.isEditing) {
                if (known) {
                    root.openNote(known);
                    opened = true;
                } else {
                    root._pendingImportOpen = slug;
                    if (!fileScannerProc.running) fileScannerProc.running = true;
                    opened = true;
                }
            }
            root._importOutcomes.push({ status: "already", name: ImportLogic.baseName(src), opened: opened });
            root._processNextImport();
            return;
        }
        importStatProc.pendingStage = "check";
        importStatProc.pendingSrc = src;
        importStatProc.pendingMode = item.mode;
        importStatProc.outText = "";
        importStatProc.command = ["env", "LC_ALL=C", "stat", "-c", "%F\t%s", "--", src];
        importStatProc.running = true;
    }

    function _onImportStatDone(exitCode) {
        var stage = importStatProc.pendingStage;
        if (stage === "verify") {
            root._onImportVerifyDone(exitCode);
            return;
        }
        var src = importStatProc.pendingSrc;
        var mode = importStatProc.pendingMode;
        var kind = "";
        var size = -1;
        if (exitCode === 0) {
            var parts = (importStatProc.outText || "").split("\n")[0].split("\t");
            if (parts.length >= 2) {
                kind = parts[0].trim();
                size = parseInt(parts[1].trim(), 10);
            }
        }
        var v = ImportLogic.validateImport(kind, size);
        if (!v.ok) {
            root._importOutcomes.push({ status: "skipped", name: ImportLogic.baseName(src), reason: v.reason, opened: false });
            root._processNextImport();
            return;
        }
        // Nombre único, nunca sobrescribir (cp/mv -n como segunda barrera)
        var unique = ImportLogic.uniqueFileName(ImportLogic.baseName(src), root._importExistingLower());
        var dst = root.notesDir + "/" + unique;
        var known = Object.assign({}, root._importKnownNames);
        known[unique.toLowerCase()] = true;
        root._importKnownNames = known;
        importFileProc.pendingSrc = src;
        importFileProc.pendingDst = dst;
        importFileProc.pendingMode = mode;
        importFileProc.pendingSrcSize = size;
        importFileProc.command = mode === "move" ? ["mv", "-n", "--", src, dst] : ["cp", "-n", "--", src, dst];
        importFileProc.running = true;
    }

    function _onImportFileDone(exitCode) {
        var src = importFileProc.pendingSrc;
        var dst = importFileProc.pendingDst;
        // Verificar destino con el mismo tamaño ANTES de dar por bueno el
        // movimiento (mv entre filesystems copia y borra; si el borrado falla
        // por solo-lectura, igual quedó copiado: no es error total)
        importStatProc.pendingStage = "verify";
        importStatProc.pendingSrc = src;
        importStatProc.pendingDst = dst;
        importStatProc.pendingMode = importFileProc.pendingMode;
        importStatProc.pendingSrcSize = importFileProc.pendingSrcSize;
        importStatProc.outText = "";
        importStatProc.command = ["env", "LC_ALL=C", "stat", "-c", "%n\t%s", "--", dst, src];
        importStatProc.running = true;
    }

    function _onImportVerifyDone(exitCode) {
        var src = importStatProc.pendingSrc;
        var dst = importStatProc.pendingDst;
        var mode = importStatProc.pendingMode;
        var wantSize = importStatProc.pendingSrcSize;
        var dstOk = false;
        var srcRemains = true;
        if (exitCode === 0) {
            var lines = (importStatProc.outText || "").split("\n");
            for (var i = 0; i < lines.length; i++) {
                var parts = lines[i].split("\t");
                if (parts.length < 2) continue;
                var p = parts[0];
                var sz = parseInt((parts[1] || "").trim(), 10);
                if (p === dst && sz === wantSize) dstOk = true;
                if (p === src) srcRemains = true;
                else if (p !== dst) { /* línea desconocida, ignorar */ }
            }
            // stat lista solo lo que existe: si src no aparece, ya no está
            if ((importStatProc.outText || "").indexOf(src) === -1) srcRemains = false;
        }
        var name = ImportLogic.baseName(dst);
        if (!dstOk) {
            root._importOutcomes.push({ status: "error", name: name, opened: false });
        } else if (mode === "move") {
            root._importOutcomes.push({ status: "moved", name: name, srcKept: srcRemains, opened: false });
            root._afterImportSuccess(dst);
        } else {
            root._importOutcomes.push({ status: "copied", name: name, opened: false });
            root._afterImportSuccess(dst);
        }
        root._processNextImport();
    }

    function _afterImportSuccess(dst) {
        // Solo abrir automáticamente si fue UN solo archivo y estamos en grilla
        var single = root._importOutcomes.length === 1 && root._importQueue.length === 0 && root._importOutcomes.filter(function(o) { return o.status === "copied" || o.status === "moved"; }).length === 1;
        if (!single || root.isEditing) return;
        var slug = root._canonSlug(ImportLogic.baseName(dst).replace(/\.(md|markdown)$/i, ""));
        var known = root.getNote(slug);
        var idx = root._importOutcomes.length - 1;
        if (known) {
            root.openNote(known);
            root._importOutcomes[idx].opened = true;
        } else {
            root._pendingImportOpen = slug;
            root._importOutcomes[idx].opened = true; // se abrirá al refrescar
            if (!fileScannerProc.running) fileScannerProc.running = true;
        }
    }

    function _finishImport() {
        root._importRunning = false;
        var summary = ImportLogic.summarizeImport(root._importOutcomes);
        var opened = false;
        var kept = 0;
        var issueName = "";
        var issueReason = "";
        for (var i = 0; i < root._importOutcomes.length; i++) {
            var o = root._importOutcomes[i];
            if (o.opened) opened = true;
            if (o.srcKept) kept++;
            if (!issueName && (o.status === "error" || o.status === "skipped")) {
                issueName = o.name || "";
                issueReason = o.reason || "";
            }
        }
        summary.opened = opened;
        summary.srcKept = kept;
        summary.issueName = issueName;
        summary.issueReason = issueReason;
        root._importOutcomes = [];
        root._importKnownNames = {};
        root.refresh();
        root.importFinished(summary);
    }

    function openNote(note) {
        root.flushPendingSave();
        root.log("[NotesService - openNote] Abriendo nota en editor:", note ? (note.slug || note.title) : "null");
        if (note) {
            var cs = root._canonSlug(note.slug || note.id);
            // No robar una importación pendiente si el usuario abrió otra nota
            if (root._pendingImportOpen !== "" && cs !== root._pendingImportOpen) {
                root._pendingImportOpen = "";
            }
            var nowStr = new Date().toISOString().replace("T", " ").substring(0, 19);
            note.lastOpened = nowStr;
            if (root._notesDict && root._notesDict[cs]) {
                root._notesDict[cs].lastOpened = nowStr;
            }
            var lom = Object.assign({}, root.lastOpenedMap);
            lom[cs] = nowStr;
            root.lastOpenedMap = lom;
            root._persistState();
        }
        root.activeNote = note;
        root.isEditing = true;
    }

    function closeNote() {
        root.log("[NotesService - closeNote] Cerrando editor de notas");
        root.flushPendingSave();
        root.activeNote = null;
        root.isEditing = false;
        root._rebuildNotes();
    }

    function openNoteBySlug(slug) {
        var cs = root._canonSlug(slug);
        if (root._notesDict[cs]) {
            openNote(root._notesDict[cs]);
            return;
        }
        for (var i = 0; i < root.notes.length; i++) {
            if (root._canonSlug(root.notes[i].slug) === cs || root._canonSlug(root.notes[i].id) === cs) {
                openNote(root.notes[i]);
                return;
            }
        }
    }

    // ── Conexión reactiva a configuración ─────────────────────────────────
    Connections {
        target: NotesConfig
        function onNotesDirChanged() {
            ensureDirProc.running = true;
        }
    }

    Component.onCompleted: {
        ensureDirProc.running = true;
    }

    Component.onDestruction: {
        root.flushPendingSave();
    }
}
