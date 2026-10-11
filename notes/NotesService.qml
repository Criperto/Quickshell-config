pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Qt.labs.folderlistmodel 2.16
import quickshell 1.0
import "."
import "MarkdownParser.js" as MD
import "ImportLogic.js" as ImportLogic
import "ImageProbe.js" as ImageProbe
import "FolderNotes.js" as FolderNotes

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

    // Escritor nativo del estado (F15.4): sin sh -c ni escapado manual.
    // El directorio se crea una vez al iniciar (stateDirProc).
    FileView {
        id: stateWriter
        path: root.statePath
        atomicWrites: true
        printErrors: true
    }

    Process {
        id: stateDirProc
        running: false
        Component.onDestruction: { running = false; }
    }

    function _persistState() {
        var payload = JSON.stringify({
            sortBy: root.sortBy,
            lastOpenedMap: root.lastOpenedMap || {},
            zoom: EditorMetrics.zoom
        });
        stateWriter.setText(payload);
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
        var s = slug || "";
        if (!s || !root._writingSlugs) return false;
        var expiry = root._writingSlugs[s];
        if (!expiry) return false;
        if (Date.now() < expiry) return true;
        delete root._writingSlugs[s];
        return false;
    }

    function _markWritingSlug(slug, durationMs) {
        var s = slug || "";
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

    // ── Identidad de archivo con extensión (F6/F15) ──────────────────────────
    // foo.md y foo.txt comparten slug pero son notas distintas: la clave interna
    // del dict y de los mapas (hashes, escrituras, borrados) es slug + ext.
    // Lógica pura en FolderNotes.js (testeada); acá wrappers del mismo nombre
    // para no tocar las ~40 llamadas. slugOfKey es pública para la UI.
    function _canonSlug(s) {
        return FolderNotes.canonSlug(s);
    }
    function _canonExt(fileName) {
        return FolderNotes.canonExt(fileName);
    }
    function _keySep() {
        return FolderNotes.keySep();
    }
    function _dictKey(slugCanon, ext) {
        return FolderNotes.dictKey(slugCanon, ext);
    }
    function _keyForFileName(fileName) {
        return FolderNotes.keyForFileName(fileName);
    }
    function _slugOfKey(key) {
        return FolderNotes.slugOfKey(key);
    }
    function slugOfKey(key) {
        return FolderNotes.slugOfKey(key);
    }
    function _extOfKey(key) {
        return FolderNotes.extOfKey(key);
    }

    // Aserción defensiva (F15.1): ninguna ruta a un Process con NUL.
    // Devuelve true si es seguro spawnear; si no, loguea y NO spawnea.
    // Pública para que el modal la use en sus mkdir/cp.
    function pathsOk(label, argv) {
        var bad = FolderNotes.firstNulPath(argv);
        if (bad !== "") {
            console.error("[NotesService] NUL en argv de " + label + ", no se ejecuta");
            return false;
        }
        return true;
    }

    // Resuelve clave de guardado: si ya es clave compuesta se usa tal cual; si es
    // slug plano se prefiere la variante existente (.md primero, luego .txt).
    function _resolveSaveKey(slug) {
        if (!slug) return "";
        if ((slug || "").indexOf(root._keySep()) !== -1) return slug;
        var canon = root._canonSlug(slug);
        var mdKey = root._dictKey(canon, "md");
        if (root._notesDict[mdKey]) return mdKey;
        var txtKey = root._dictKey(canon, "txt");
        if (root._notesDict[txtKey]) return txtKey;
        return mdKey;
    }

    // ¿La nota activa es la de esta clave? Compara por key (slug+ext); si la
    // activa aún no tiene key (objeto a medio construir), cae a comparar slug.
    function _activeIsKey(key, slug) {
        if (!root.activeNote) return false;
        if (root.activeNote.key) return root.activeNote.key === key;
        return root._canonSlug(root.activeNote.slug) === slug || root._canonSlug(root.activeNote.id) === slug;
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
        nameFilters: ["*.md", "*.txt"]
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
                fileScannerProc.command = ["find", root.notesDir, "-type", "f", "(", "-name", "*.md", "-o", "-name", "*.txt", ")", "!", "-path", "*/.*/*", "-printf", "%P\t%p\t%T@\n"];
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
        command: ["find", root.notesDir, "-type", "f", "(", "-name", "*.md", "-o", "-name", "*.txt", ")", "!", "-path", "*/.*/*", "-printf", "%P\t%p\t%T@\n"]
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
            if (exitCode !== 0) {
                // No reconciliar con un scan fallido: conservar lo conocido (F6-fix).
                // Un wipe acá vaciaba la grilla en silencio.
                console.warn("[NotesService] find de notas falló con código:", exitCode, "dir:", root.notesDir);
                root._discoveredFilesList = [];
                return;
            }
            root._reconcileFilesModel();
        }
    }

    function _reconcileFilesModel() {
        var discovered = root._discoveredFilesList;
        root._discoveredFilesList = [];
        root.log("[NotesService] Scan en", root.notesDir, ": descubiertos", discovered.length, "archivos");

        var discoveredPaths = {};
        for (var i = 0; i < discovered.length; i++) {
            discoveredPaths[discovered[i].filePath] = discovered[i];
        }

        // 1. Eliminar archivos que ya no existen en disco
        for (var j = filesModel.count - 1; j >= 0; j--) {
            var item = filesModel.get(j);
            if (!discoveredPaths[item.filePath]) {
                var delKey = root._keyForFileName(item.fileName);
                for (var dk in root._notesDict) {
                    if (dk === delKey) {
                        delete root._notesDict[dk];
                    }
                }
                delete root._notesDict[delKey];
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

        // Si cambió la cantidad de archivos, re-probar imágenes (llegaron o se
        // fueron archivos que pueden referenciar assets nuevos)
        if (filesModel.count !== root._lastProbeCount) {
            root._lastProbeCount = filesModel.count;
            imageProbeDebounce.restart();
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
                    var lkey = root._keyForFileName(noteDelegate.fileName);
                    if (root._isWritingSlug(lkey)) {
                        if (root.debug) console.log("[StateDebug:Echo] onLoaded ignorado por escritura interna activa para:", lkey);
                        return;
                    }
                    var content = text();
                    if (root.debug) console.log("[StateDebug:FileView] onLoaded procesando contenido para:", lkey, "bytes:", content ? content.length : 0);
                    root._onNoteContentLoaded(noteDelegate.fileName, noteDelegate.filePath, false, noteDelegate.fileModified, content);
                }

                onFileChanged: {
                    var fkey = root._keyForFileName(noteDelegate.fileName);
                    if (root._isWritingSlug(fkey)) {
                        if (root.debug) console.log("[StateDebug:Echo] onFileChanged ignorado (eco de guardado propio) para:", fkey);
                        return;
                    }
                    if (root.debug) console.log("[StateDebug:External] onFileChanged detectado para:", fkey, "- programando reload()");
                    noteDelegate.reloadDebounce.restart();
                }
            }

            Component.onDestruction: {
                root._onNoteRemoved(fileName);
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
            var oldKey = renameProc.pendingOldSlug;
            var newKey = renameProc.pendingNewSlug;
            var oldS = root._slugOfKey(oldKey);
            var newS = root._slugOfKey(newKey);
            var ext = root._extOfKey(oldKey);
            var newT = renameProc.pendingNewTitle;
            var cb = renameProc.pendingCallback;
            renameProc.pendingOldSlug = "";
            renameProc.pendingNewSlug = "";
            renameProc.pendingNewTitle = "";
            renameProc.pendingCallback = null;

            if (exitCode === 0) {
                root.log("[NotesService - renameNote] Renombrado exitoso:", oldKey, "->", newKey);
                var existing = root._notesDict[oldKey];
                if (existing) {
                    delete root._notesDict[oldKey];
                    delete root._lastContentHash[oldKey];
                    existing.id = newS;
                    existing.slug = newS;
                    existing.key = newKey;
                    var slash = existing.filePath ? existing.filePath.lastIndexOf("/") : -1;
                    var dir = slash !== -1 ? existing.filePath.substring(0, slash) : root.notesDir;
                    var baseFname = (newS.indexOf("/") !== -1 ? newS.substring(newS.lastIndexOf("/") + 1) : newS) + "." + ext;
                    existing.fileName = baseFname;
                    existing.filePath = dir + "/" + baseFname;
                    if (newT) existing.title = newT;
                    root._notesDict[newKey] = existing;
                }
                if (root._activeIsKey(oldKey, oldS)) {
                    if (existing) root.activeNote = existing;
                }
                if (!fileScannerProc.running) {
                    fileScannerProc.running = true;
                }
                root._rebuildNotes();
                if (typeof cb === "function") cb(newKey, true);
            } else {
                console.warn("[NotesService - renameNote] Error al renombrar con mv código:", exitCode);
                if (typeof cb === "function") cb(oldKey, false);
            }

            var defItem = (root._deferredSaves && (root._deferredSaves[oldKey] || root._deferredSaves[newKey]));
            if (defItem) {
                var defSavesCopy = Object.assign({}, root._deferredSaves);
                delete defSavesCopy[oldKey];
                delete defSavesCopy[newKey];
                root._deferredSaves = defSavesCopy;
                var destKey = (exitCode === 0) ? newKey : oldKey;
                root.queueSave(destKey, defItem.data, defItem.callback);
            }

            if (root._renameQueue && root._renameQueue.length > 0) {
                var nextRename = root._renameQueue.shift();
                root.renameNote(nextRename.oldSlug, nextRename.newTitle, nextRename.callback, nextRename.extHint);
            }
        }
    }

    // Proceso seguro de eliminación a papelera (P0-6)
    Process {
        id: trashProc
        property string pendingSlug: ""
        property string pendingPath: ""

        onExited: exitCode => {
            var tkey = trashProc.pendingSlug;
            var path = trashProc.pendingPath;
            trashProc.pendingSlug = "";
            trashProc.pendingPath = "";

            if (exitCode === 0) {
                root.log("[NotesService - deleteNote] gio trash exitoso para:", tkey);
                root._finalizeDeletion(tkey);
            } else {
                root.log("[NotesService - deleteNote] gio trash falló, usando fallback local a .trash/");
                var ts = Date.now();
                var safeBase = root._slugOfKey(tkey).replace(/\//g, "_");
                var trashDir = root.notesDir + "/.trash";
                var fallbackDest = trashDir + "/" + safeBase + "_" + ts + "." + root._extOfKey(tkey);
                fallbackTrashProc.pendingSlug = tkey;
                var fbArgs = ["bash", "-c", 'mkdir -p "$1" && mv -n -- "$2" "$3"', "_", trashDir, path, fallbackDest];
                if (root.pathsOk("fallbackTrash", fbArgs)) {
                    fallbackTrashProc.command = fbArgs;
                    fallbackTrashProc.running = true;
                }
            }
        }
    }

    Process {
        id: fallbackTrashProc
        property string pendingSlug: ""
        onExited: exitCode => {
            var fkey = fallbackTrashProc.pendingSlug;
            fallbackTrashProc.pendingSlug = "";
            if (exitCode === 0) {
                root._finalizeDeletion(fkey);
            } else {
                console.error("[NotesService] Falló el borrado de respaldo de la nota:", fkey);
                delete root._deletingSlugs[fkey];
                root._rebuildNotes();
            }
        }
    }

    // ── Subproceso directo de captura de imagen del portapapeles ──────────
    Process {
        id: pasteImgProc
        property var pendingCallback: null
        property string pendingBase: ""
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
                if (pasteImgProc.pendingBase !== "") {
                    root.registerImagePath(pasteImgProc.pendingBase + "/" + tag);
                }
                pasteImgProc.pendingBase = "";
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
        var key = root._keyForFileName(fileName);
        var slug = root._slugOfKey(key);
        if (root._deletingSlugs[key]) return;

        var contentHash = _contentHash(content);
        var lastKnownHash = root._lastContentHash[key];

        if (root.debug) console.log("[StateDebug:ContentLoaded] key:", key, "hash:", contentHash, "lastKnown:", lastKnownHash);

        // Si ya conocemos el hash y coincide con lo que ya guardamos, es eco y no hacemos nada
        if (lastKnownHash !== undefined && contentHash === lastKnownHash) {
            if (root.debug) console.log("[StateDebug:Echo] Hash idéntico al último guardado, ignorando recarga para:", key);
            return;
        }

        var parsed = MD.parseNote(fileName, filePath, fileIsDir, content);
        parsed.slug = slug;
        parsed.id = slug;
        parsed.key = key;
        if (fileModified) {
            var mIso = (fileModified instanceof Date) ? fileModified.toISOString().replace("T", " ").substring(0, 19) : (typeof fileModified === "string" ? fileModified : new Date(fileModified).toISOString().replace("T", " ").substring(0, 19));
            parsed.fileModified = mIso;
            if (!parsed.modified) {
                parsed.modified = mIso;
            }
        }
        root._notesDict[key] = parsed;
        root._lastContentHash[key] = contentHash;

        if (root._activeIsKey(key, slug)) {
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

    function _onNoteRemoved(fileName) {
        if (!fileName) return;
        var key = (fileName.indexOf(root._keySep()) !== -1) ? fileName : root._keyForFileName(fileName);
        root.log("[NotesService] Archivo removido detectado:", key);
        delete root._notesDict[key];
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
        var seenKeys = {};
        for (var k in root._notesDict) {
            if (root._deletingSlugs && root._deletingSlugs[k]) continue;
            if (seenKeys[k]) continue;
            seenKeys[k] = true;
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
        root.log("[NotesService] Notas en memoria:", arr.length, "dir:", root.notesDir);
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
        imageProbeDebounce.restart();
    }

    // ── Generación de slug único garantizado sin colisiones (P0-2) ───────
    // La unicidad se chequea por clave (slug+ext): foo.md y foo.txt coexisten.
    function _uniqueSlug(base, excludeId, ext) {
        var slug = root._canonSlug(base) || "nota";
        var e = (ext === "txt") ? "txt" : "md";
        var excludeCanon = root._canonSlug(excludeId);
        if (root._notesDict[root._dictKey(slug, e)] && slug !== excludeCanon) {
            var counter = 2;
            while (root._notesDict[root._dictKey(slug + "_" + counter, e)] && (slug + "_" + counter) !== excludeCanon) {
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
            if (root._saveQueue[i].key === item.key) {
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
        var targetKey = root._currentWriteItem.key || root._dictKey(root._canonSlug(targetSlug), root._canonExt(root._currentWriteItem.targetPath));
        var serialized = root._currentWriteItem.serialized;
        var targetPath = root._currentWriteItem.targetPath;

        root._markWritingSlug(targetKey, 2000);
        root._lastContentHash[targetKey] = _contentHash(serialized);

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
            var itemKey = item.key || root._dictKey(root._canonSlug(item.slug), root._canonExt(item.targetPath));
            root._markWritingSlug(itemKey, 1200);
            root._lastContentHash[itemKey] = _contentHash(item.serialized);
            if (root._failedItems && root._failedItems[itemKey]) {
                var failedCopy = Object.assign({}, root._failedItems);
                delete failedCopy[itemKey];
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
            var failKey = item.key || root._dictKey(root._canonSlug(item.slug), root._canonExt(item.targetPath));
            root._markWritingSlug(failKey, 100);
            item.retryCount = (item.retryCount || 0) + 1;
            var failedMap = Object.assign({}, root._failedItems);
            failedMap[failKey] = item;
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

        var isFolder = !!noteData.isFolderNote;
        var targetPath = noteData.filePath;
        var fileName = noteData.fileName;
        // La extensión se conserva: la del archivo existente o .md al crear
        var ext = root._canonExt(targetPath || fileName || (noteData.format === "txt" ? "x.txt" : "x.md"));
        var key = root._dictKey(slug, ext);

        if (root._deletingSlugs[key]) {
            root.log("[NotesService - saveNote] Ignorando guardado para nota en eliminación:", key);
            return;
        }

        if (!targetPath) {
            slug = _uniqueSlug(slug, null, ext);
            key = root._dictKey(slug, ext);
            fileName = slug + "." + ext;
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
        parsed.key = key;
        var nowStr = new Date().toISOString().replace("T", " ").substring(0, 19);
        parsed.fileModified = nowStr;
        if (!parsed.modified) parsed.modified = nowStr;

        // Pre-registrar hash y marcar escritura activa para evitar ecos en FileView
        root._markWritingSlug(key, 2000);
        root._lastContentHash[key] = _contentHash(serialized);

        root._notesDict[key] = parsed;

        if (root._activeIsKey(key, slug)) {
            Object.assign(root.activeNote, parsed);
        }

        if (root.isEditing) {
            root._rebuildPending = true;
        } else {
            root._rebuildNotes();
        }

        if (root.debug) console.log("[StateDebug:Save] saveNote encolando:", targetPath, "hash:", root._lastContentHash[key]);
        _enqueueWrite({
            slug: slug,
            key: key,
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
        var key = root._resolveSaveKey(slug);
        var canon = root._slugOfKey(key);
        if (!canon || !data || root._deletingSlugs[key]) return;
        if (renameProc.running && (renameProc.pendingOldSlug === key || renameProc.pendingNewSlug === key)) {
            var defCopy = Object.assign({}, root._deferredSaves);
            defCopy[key] = { slug: key, data: data, callback: callback };
            root._deferredSaves = defCopy;
            return;
        }
        var existing = root._notesDict[key] || root.activeNote || {};
        var updated = Object.assign({}, existing, data);
        updated.slug = canon;
        updated.id = canon;
        updated.key = key;

        if (data.title !== undefined) updated.title = data.title;
        if (data.subtitle !== undefined) updated.subtitle = data.subtitle;
        if (data.content !== undefined) {
            updated.content = data.content;
            updated.body = data.content;
            updated.preview = MD.getCleanPreview(data.content);
        }
        if (data.pinned !== undefined) updated.pinned = data.pinned;
        updated.modified = new Date().toISOString().replace("T", " ").substring(0, 19);

        if (root._drafts && root._drafts[key]) {
            var draftInfo = root._drafts[key];
            var curT = (data.title !== undefined ? data.title : updated.title || "").trim();
            var curB = (data.content !== undefined ? data.content : updated.content || "").trim();
            if (curT !== (draftInfo.title || "").trim() || curB !== (draftInfo.content || "").trim()) {
                root.clearDraft(key);
            }
        }

        root._notesDict[key] = updated;

        if (root._activeIsKey(key, canon)) {
            Object.assign(root.activeNote, updated);
        }

        if (root.saveState !== "saving") {
            root.saveState = "dirty";
        }
        if (root.debug) console.log("[StateDebug:Save] queueSave -> saveState dirty para:", key);

        root._pendingSlug = key;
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

    // oldSlug puede ser clave compuesta (slug+ext) o slug plano (+extHint).
    // Los callbacks siempre reciben CLAVES. La extensión se conserva.
    function renameNote(oldSlug, newTitle, callback, extHint) {
        var oldKey = ((oldSlug || "").indexOf(root._keySep()) !== -1) ? oldSlug : null;
        var oldCanon = oldKey ? root._slugOfKey(oldKey) : root._canonSlug(oldSlug);
        if (!oldCanon) {
            if (typeof callback === "function") callback(oldSlug, false);
            return;
        }
        var ext = oldKey ? root._extOfKey(oldKey) : (extHint === "txt" ? "txt" : "");
        if (!ext) {
            var mdK = root._dictKey(oldCanon, "md");
            var txK = root._dictKey(oldCanon, "txt");
            ext = (root._notesDict[txK] && !root._notesDict[mdK]) ? "txt" : "md";
        }
        oldKey = root._dictKey(oldCanon, ext);

        root.flushPendingSave();

        if (renameProc.running) {
            root._renameQueue.push({ oldSlug: oldKey, newTitle: newTitle, callback: callback, extHint: ext });
            return;
        }

        var subfolder = oldCanon.indexOf("/") !== -1 ? oldCanon.substring(0, oldCanon.lastIndexOf("/") + 1) : "";
        var baseTitle = newTitle.indexOf("/") !== -1 ? newTitle.substring(newTitle.lastIndexOf("/") + 1) : newTitle;
        var titleSlug = MD.slugify(baseTitle);
        var baseTargetSlug = _uniqueSlug(titleSlug, oldCanon.substring(subfolder.length), ext);
        var targetSlug = subfolder + baseTargetSlug;
        var targetKey = root._dictKey(targetSlug, ext);

        if (targetKey === oldKey) {
            var existingNote = root._notesDict[oldKey];
            if (existingNote) {
                existingNote.title = newTitle;
                // saveNote informa el objeto guardado; el contrato de renameNote
                // es (key, success): adaptar acá
                root.saveNote(existingNote, function() {
                    if (typeof callback === "function") callback(oldKey, true);
                });
            } else if (typeof callback === "function") {
                callback(oldKey, false);
            }
            return;
        }

        var existingNote = root._notesDict[oldKey];
        var parentDir = root.notesDir;
        if (existingNote && existingNote.filePath) {
            var lastSlash = existingNote.filePath.lastIndexOf("/");
            if (lastSlash !== -1) {
                parentDir = existingNote.filePath.substring(0, lastSlash);
            }
        }
        var oldPath = (existingNote && existingNote.filePath) ? existingNote.filePath : (root.notesDir + "/" + oldCanon + "." + ext);
        var newFileName = (targetSlug.indexOf("/") !== -1 ? targetSlug.substring(targetSlug.lastIndexOf("/") + 1) : targetSlug) + "." + ext;
        var newPath = parentDir + "/" + newFileName;

        renameProc.pendingOldSlug = oldKey;
        renameProc.pendingNewSlug = targetKey;
        renameProc.pendingNewTitle = newTitle;
        renameProc.pendingCallback = callback;
        var rnArgs = ["sh", "-c", '[ ! -e "$2" ] && mv -- "$1" "$2"', "_", oldPath, newPath];
        if (root.pathsOk("rename", rnArgs)) {
            renameProc.command = rnArgs;
            renameProc.running = true;
        }
    }

    // Acepta clave compuesta (directo) o slug plano (.md primero, luego .txt).
    // Se mantiene por compatibilidad (wikilinks); el resto usa claves.
    function getNote(slug) {
        if (!slug) return null;
        if ((slug || "").indexOf(root._keySep()) !== -1) return root._notesDict[slug] || null;
        var cs = root._canonSlug(slug);
        return root._notesDict[root._dictKey(cs, "md")] || root._notesDict[root._dictKey(cs, "txt")] || null;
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
        var slug = _uniqueSlug(baseSlug, null, "md");
        var key = root._dictKey(root._canonSlug(slug), "md");
        if (root._deletingSlugs[key]) delete root._deletingSlugs[key];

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
        draftsCopy[key] = { title: title, content: content };
        root._drafts = draftsCopy;

        saveNote(noteObj, function(saved) {
            root.log("[NotesService - createNote] Nota persistida, abriendo editor para:", slug);
            openNote(saved || noteObj);
        });
    }

    function isUntouchedDraft(slug) {
        var key = ((slug || "").indexOf(root._keySep()) !== -1) ? slug : root._resolveSaveKey(slug);
        if (!key || !root._drafts || !root._drafts[key]) return false;
        var draft = root._drafts[key];
        var current = root.getNote(key);
        if (!current) return false;
        var curTitle = (current.title || "").trim();
        var curBody = (current.content || current.body || "").trim();
        var draftTitle = (draft.title || "").trim();
        var draftBody = (draft.content || "").trim();
        return (curTitle === draftTitle && curBody === draftBody);
    }

    function clearDraft(slug) {
        var key = ((slug || "").indexOf(root._keySep()) !== -1) ? slug : root._resolveSaveKey(slug);
        if (key && root._drafts && root._drafts[key]) {
            var draftsCopy = Object.assign({}, root._drafts);
            delete draftsCopy[key];
            root._drafts = draftsCopy;
        }
    }

    // slug puede ser clave compuesta o slug plano (se resuelve md primero)
    function deleteNote(slug) {
        var key = root._resolveSaveKey(slug);
        var canon = root._slugOfKey(key);
        if (!canon) return;

        // Resolver la clave real: puede venir solo por filesModel (nota aún no
        // parseada) o con otra extensión que la resuelta por defecto
        var note = root._notesDict[key];
        if (!note) {
            for (var m = 0; m < filesModel.count; m++) {
                var it = filesModel.get(m);
                if (root._slugOfKey(root._keyForFileName(it.fileName)) === canon) {
                    key = root._keyForFileName(it.fileName);
                    note = { filePath: it.filePath, fileName: it.fileName, isFolderNote: false };
                    break;
                }
            }
        }
        if (!note) return;
        root.log("[NotesService - deleteNote] Solicitud para borrar nota:", key);

        root._deletingSlugs[key] = true;
        if (root._pendingSlug === key) {
            root._pendingSave = null;
            root._pendingSlug = "";
            root._pendingCallback = null;
            saveDebounceTimer.stop();
        }

        if (root._activeIsKey(key, canon)) {
            root.log("[NotesService - deleteNote] Cerrando editor antes de borrar");
            root.activeNote = null;
            root.isEditing = false;
        }

        delete root._notesDict[key];
        root._rebuildNotes();

        if (!note) {
            return;
        }

        var targetPath = note.isFolderNote ? note.baseFolder : note.filePath;
        root.log("[NotesService - deleteNote] Eliminando archivo a papelera:", targetPath);

        trashProc.pendingSlug = key;
        trashProc.pendingPath = targetPath;
        var trashArgs = ["gio", "trash", targetPath];
        if (root.pathsOk("trash", trashArgs)) {
            trashProc.command = trashArgs;
            trashProc.running = true;
        }
    }

    // Reciben clave compuesta (la UI ya trabaja con keys); aceptan slug plano.
    function markPendingDelete(slug) {
        var key = root._resolveSaveKey(slug);
        if (!key) return;
        root._deletingSlugs[key] = true;
        root._rebuildNotes();
    }

    function cancelPendingDelete(slug) {
        var key = root._resolveSaveKey(slug);
        if (!key) return;
        delete root._deletingSlugs[key];
        root._rebuildNotes();
    }

    function isPendingDelete(slug) {
        var key = root._resolveSaveKey(slug);
        return !!(key && root._deletingSlugs && root._deletingSlugs[key]);
    }

    function _finalizeDeletion(slug) {
        var key = ((slug || "").indexOf(root._keySep()) !== -1) ? slug : root._resolveSaveKey(slug);
        delete root._notesDict[key];
        delete root._deletingSlugs[key];
        delete root._lastContentHash[key];

        for (var j = filesModel.count - 1; j >= 0; j--) {
            var item = filesModel.get(j);
            if (root._keyForFileName(item.fileName) === key) {
                filesModel.remove(j);
            }
        }

        root._rebuildNotes();
        root.noteDeleted(root._slugOfKey(key));
        if (!fileScannerProc.running) {
            fileScannerProc.running = true;
        }
        root.log("[NotesService - deleteNote] Nota eliminada con éxito:", key);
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

        var key = root._resolveSaveKey(slug);
        var note = root._notesDict[key];
        var baseDir = (note && note.baseFolder) ? note.baseFolder : root.notesDir;
        var safeSlug = root._slugOfKey(key).replace(/\//g, "_");
        var assetsDir = baseDir + "/assets/" + safeSlug;
        var baseName = "img_clip_" + Date.now();
        var relPrefix = "assets/" + safeSlug + "/";

        pasteImgProc.pendingCallback = callback || null;
        pasteImgProc.pendingBase = baseDir;
        pasteImgProc.savedRelTag = "";
        var pasteArgs = [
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
        if (root.pathsOk("pasteImage", pasteArgs)) {
            pasteImgProc.command = pasteArgs;
            pasteImgProc.running = true;
        }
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
            // F6: .md y .txt (el watcher descubre ambas)
            var iext = ImportLogic.getExtension(local);
            if (iext !== "md" && iext !== "txt") continue;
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
        // Ya está dentro de la carpeta: no copiar ni mover, solo abrir (en grilla).
        // Clave con ruta relativa para que valga también en subcarpetas.
        if (ImportLogic.isInsideDir(src, root.notesDir)) {
            var rel = src;
            var prefix = root.notesDir + "/";
            if (rel.indexOf(prefix) === 0) rel = rel.substring(prefix.length);
            var akey = root._keyForFileName(rel);
            var known = root.getNote(akey);
            var opened = false;
            if (!root.isEditing) {
                if (known) {
                    root.openNote(known);
                    opened = true;
                } else {
                    root._pendingImportOpen = akey;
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
        var statArgs = ["env", "LC_ALL=C", "stat", "-c", "%F\t%s", "--", src];
        if (root.pathsOk("importStat", statArgs)) {
            importStatProc.command = statArgs;
            importStatProc.running = true;
        } else {
            root._importOutcomes.push({ status: "skipped", name: ImportLogic.baseName(src), reason: "type", opened: false });
            root._processNextImport();
        }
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
        if (exitCode !== 0) {
            console.warn("[NotesService] stat de importación falló para:", src, "código:", exitCode);
        }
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
        var fileArgs = mode === "move" ? ["mv", "-n", "--", src, dst] : ["cp", "-n", "--", src, dst];
        if (root.pathsOk("importFile", fileArgs)) {
            importFileProc.command = fileArgs;
            importFileProc.running = true;
        } else {
            root._importOutcomes.push({ status: "error", name: ImportLogic.baseName(src), opened: false });
            root._processNextImport();
        }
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
        var verifyArgs = ["env", "LC_ALL=C", "stat", "-c", "%n\t%s", "--", dst, src];
        if (root.pathsOk("importVerify", verifyArgs)) {
            importStatProc.command = verifyArgs;
            importStatProc.running = true;
        } else {
            root._importOutcomes.push({ status: "error", name: ImportLogic.baseName(dst), opened: false });
            root._processNextImport();
        }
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
        var skey = root._keyForFileName(ImportLogic.baseName(dst));
        var known = root.getNote(skey);
        var idx = root._importOutcomes.length - 1;
        if (known) {
            root.openNote(known);
            root._importOutcomes[idx].opened = true;
        } else {
            root._pendingImportOpen = skey;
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

    // ── Existencia de imágenes locales (F7) ───────────────────────────────
    // Un solo find sobre el árbol + un stat en lote para absolutas externas.
    // Los delegates no setean source hasta saber que existe ("yes") o que es
    // remota: así no hay warnings "Cannot open". La caché se invalida con
    // refresh/rescan-con-cambios y se registra al agregar imágenes desde la app.
    property var _imageExists: ({})
    property bool imageProbeReady: false
    property int imageProbeSeq: 0
    property int _lastProbeCount: -1

    // "yes" | "no" | "remote" | "unknown" (sin probe aún: no setear source)
    function imageStateFor(src, baseFolder) {
        var abs = ImageProbe.resolveLocal(baseFolder || "", src || "");
        if (!abs) {
            if ((src || "").trim() === "") return "no";
            return "remote";
        }
        if (!root.imageProbeReady) return "unknown";
        return root._imageExists[abs] ? "yes" : "no";
    }

    function imageExistsCached(absPath) {
        return !!(absPath && root._imageExists && root._imageExists[absPath]);
    }

    function registerImagePath(absPath) {
        if (!absPath) return;
        var m = Object.assign({}, root._imageExists);
        m[absPath] = true;
        root._imageExists = m;
        root.imageProbeSeq++;
    }

    Process {
        id: imageProbeProc
        property string stage: "assets" // "assets" | "absolutes"
        property string outText: ""
        property var pendingFound: ({})
        running: false
        stdout: SplitParser {
            onRead: (line) => { imageProbeProc.outText += line + "\n"; }
        }
        onExited: exitCode => root._onImageProbeDone(exitCode)
        Component.onDestruction: { running = false; }
    }

    Timer {
        id: imageProbeDebounce
        interval: 1200
        repeat: false
        onTriggered: root.runImageProbe()
    }

    function _sameImageSet(a, b) {
        var ka = Object.keys(a || {});
        var kb = Object.keys(b || {});
        if (ka.length !== kb.length) return false;
        for (var i = 0; i < ka.length; i++) {
            if (!b[ka[i]]) return false;
        }
        return true;
    }

    function runImageProbe() {
        if (imageProbeProc.running || !root.notesDir) return;
        // No invalidar lo conocido al re-sondear: solo la primera vez se
        // muestra placeholder (F15.3). Al terminar se actualiza si cambió.
        if (Object.keys(root._imageExists).length === 0) {
            root.imageProbeReady = false;
        }
        imageProbeProc.stage = "assets";
        imageProbeProc.outText = "";
        imageProbeProc.command = ["find", root.notesDir, "-type", "f", "(", "-iname", "*.png", "-o", "-iname", "*.jpg", "-o", "-iname", "*.jpeg", "-o", "-iname", "*.webp", "-o", "-iname", "*.gif", "-o", "-iname", "*.bmp", "-o", "-iname", "*.svg", ")"];
        imageProbeProc.running = true;
    }

    function _publishImageSet(found) {
        // Publicar una sola vez y solo si cambió: sin parpadeo (F15.3)
        if (!_sameImageSet(root._imageExists, found)) {
            root._imageExists = found;
            root.imageProbeSeq++;
        }
        root.imageProbeReady = true;
    }

    function _onImageProbeDone(exitCode) {
        if (imageProbeProc.stage === "absolutes") {
            if (exitCode !== 0) {
                console.warn("[NotesService] stat de imágenes falló, código:", exitCode);
            } else {
                var doneLines = (imageProbeProc.outText || "").split("\n");
                var doneMap = Object.assign({}, imageProbeProc.pendingFound);
                for (var i = 0; i < doneLines.length; i++) {
                    var dp = doneLines[i].trim();
                    if (dp) doneMap[dp] = true;
                }
                imageProbeProc.pendingFound = {};
                root._publishImageSet(doneMap);
                return;
            }
            root.imageProbeReady = true;
            return;
        }
        var found = {};
        if (exitCode !== 0) {
            console.warn("[NotesService] find de imágenes falló, código:", exitCode);
        } else {
            var lines = (imageProbeProc.outText || "").split("\n");
            for (var j = 0; j < lines.length; j++) {
                var lp = lines[j].trim();
                if (lp) found[lp] = true;
            }
        }
        // Referencias absolutas o file:// fuera del árbol: un stat en lote.
        // Solo se publica si el conjunto cambió (sin parpadeo, F15.3).
        var abs = [];
        var seen = {};
        for (var k in root._notesDict) {
            var note = root._notesDict[k];
            if (!note) continue;
            var base = note.baseFolder || root.notesDir;
            var assets = note.assets || [];
            for (var a = 0; a < assets.length && abs.length < 200; a++) {
                var ap = ImageProbe.resolveLocal(base, assets[a] || "");
                if (ap && !found[ap] && !seen[ap]) {
                    seen[ap] = true;
                    abs.push(ap);
                }
            }
        }
        if (abs.length === 0) {
            root._publishImageSet(found);
            return;
        }
        imageProbeProc.pendingFound = found;
        imageProbeProc.stage = "absolutes";
        imageProbeProc.outText = "";
        imageProbeProc.command = ["env", "LC_ALL=C", "stat", "-c", "%n", "--"].concat(abs);
        imageProbeProc.running = true;
    }

    function openNote(note) {
        root.flushPendingSave();
        root.log("[NotesService - openNote] Abriendo nota en editor:", note ? (note.slug || note.title) : "null");
        if (note) {
            var nkey = note.key || root._resolveSaveKey(note.slug || note.id);
            // No robar una importación pendiente si el usuario abrió otra nota
            if (root._pendingImportOpen !== "" && nkey !== root._pendingImportOpen) {
                root._pendingImportOpen = "";
            }
            var cs = root._canonSlug(note.slug || note.id);
            var nowStr = new Date().toISOString().replace("T", " ").substring(0, 19);
            note.lastOpened = nowStr;
            if (root._notesDict && root._notesDict[nkey]) {
                root._notesDict[nkey].lastOpened = nowStr;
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
        // Acepta clave o slug plano (.md primero, luego .txt). Se mantiene por
        // compatibilidad (wikilinks en BlockEditor).
        var found = root.getNote(slug);
        if (found) {
            openNote(found);
            return;
        }
        var cs = root._canonSlug(slug);
        for (var i = 0; i < root.notes.length; i++) {
            if (root._canonSlug(root.notes[i].slug) === cs || root._canonSlug(root.notes[i].id) === cs) {
                openNote(root.notes[i]);
                return;
            }
        }
    }

    // ── Conversión .txt → .md (F6) ──────────────────────────────────────────
    // Mueve el archivo conservando el contenido tal cual, por el pipeline propio
    // (no un mv suelto): actualiza dict, hashes, watchers y la nota activa EN EL
    // LUGAR (mismo objeto) para que el editor no recargue y conserve cursor.
    Timer {
        id: convertWaitTimer
        interval: 150
        repeat: false
        property string pendingKey: ""
        property var pendingCb: null
        onTriggered: {
            if (root._isWriting || root._saveQueue.length > 0 || renameProc.running) {
                convertWaitTimer.restart();
                return;
            }
            var k = convertWaitTimer.pendingKey;
            var cb = convertWaitTimer.pendingCb;
            convertWaitTimer.pendingKey = "";
            convertWaitTimer.pendingCb = null;
            root._doConvertTxtToMd(k, cb);
        }
    }

    Process {
        id: convertProc
        property string pendingOldKey: ""
        property string pendingNewKey: ""
        property string pendingNewFileName: ""
        property string pendingNewPath: ""
        property var pendingCallback: null
        running: false
        onExited: exitCode => root._onConvertDone(exitCode)
        Component.onDestruction: { running = false; }
    }

    function convertTxtToMd(slug, callback) {
        var key = root._resolveSaveKey(slug);
        root.flushPendingSave();
        // Esperar escrituras y renombrados en vuelo: el mv no debe correr con
        // un guardado a la ruta vieja pendiente (recrearía el .txt)
        if (root._isWriting || root._saveQueue.length > 0 || renameProc.running) {
            convertWaitTimer.pendingKey = key;
            convertWaitTimer.pendingCb = (typeof callback === "function") ? callback : null;
            convertWaitTimer.restart();
            return;
        }
        root._doConvertTxtToMd(key, callback);
    }

    function _doConvertTxtToMd(key, callback) {
        key = root._resolveSaveKey(key);
        if (root._extOfKey(key) !== "txt") {
            if (typeof callback === "function") callback(key, false);
            return;
        }
        if (convertProc.running) {
            if (typeof callback === "function") callback(key, false);
            return;
        }
        var note = root._notesDict[key];
        if (!note || !note.filePath) {
            if (typeof callback === "function") callback(key, false);
            return;
        }
        var body = (note.body !== undefined && note.body !== null) ? note.body : (note.content || "");
        var slash = note.filePath.lastIndexOf("/");
        var dir = slash !== -1 ? note.filePath.substring(0, slash) : root.notesDir;
        var newFileName = ImportLogic.uniqueFileName(ImportLogic.replaceExtension(note.fileName, "md"), root._importExistingLower());
        var newPath = dir + "/" + newFileName;
        var newKey = root._dictKey(root._canonSlug(newFileName.replace(/\.md$/i, "")), "md");
        convertProc.pendingOldKey = key;
        convertProc.pendingNewKey = newKey;
        convertProc.pendingNewFileName = newFileName;
        convertProc.pendingNewPath = newPath;
        convertProc.pendingCallback = (typeof callback === "function") ? callback : null;
        // El contenido ya está guardado (flush) y verificado en dict: mv -n directo
        var cvArgs = ["sh", "-c", '[ ! -e "$2" ] && mv -- "$1" "$2"', "_", note.filePath, newPath];
        if (root.pathsOk("convert", cvArgs)) {
            convertProc.command = cvArgs;
            convertProc.running = true;
        } else if (typeof callback === "function") {
            callback(key, false);
        }
    }

    function _onConvertDone(exitCode) {
        var oldKey = convertProc.pendingOldKey;
        var newKey = convertProc.pendingNewKey;
        var newFileName = convertProc.pendingNewFileName;
        var newPath = convertProc.pendingNewPath;
        var cb = convertProc.pendingCallback;
        convertProc.pendingOldKey = "";
        convertProc.pendingNewKey = "";
        convertProc.pendingNewFileName = "";
        convertProc.pendingNewPath = "";
        convertProc.pendingCallback = null;
        if (exitCode !== 0) {
            console.warn("[NotesService - convertTxtToMd] Falló la conversión, código:", exitCode);
            if (typeof cb === "function") cb(oldKey, false);
            return;
        }
        var existing = root._notesDict[oldKey];
        if (!existing || !newFileName) {
            if (typeof cb === "function") cb(oldKey, false);
            return;
        }
        var body = (existing.body !== undefined && existing.body !== null) ? existing.body : (existing.content || "");
        var newSlug = root._slugOfKey(newKey);
        // Reparsear como .md con el mismo contenido (sin inyectar frontmatter)
        var rebuilt = MD.parseNote(newFileName, newPath, false, body);
        rebuilt.slug = newSlug;
        rebuilt.id = newSlug;
        rebuilt.key = newKey;
        rebuilt.title = existing.title;
        rebuilt.pinned = !!existing.pinned;
        rebuilt.created = existing.created || rebuilt.created;
        rebuilt.fileModified = new Date().toISOString().replace("T", " ").substring(0, 19);
        if (!rebuilt.modified) rebuilt.modified = rebuilt.fileModified;
        delete root._notesDict[oldKey];
        delete root._lastContentHash[oldKey];
        delete root._deletingSlugs[oldKey];
        root._notesDict[newKey] = rebuilt;
        root._lastContentHash[newKey] = _contentHash(MD.serializeNote(rebuilt, body));
        root._markWritingSlug(newKey, 1200);
        if (root.activeNote && (root.activeNote.key === oldKey || (!root.activeNote.key && root._canonSlug(root.activeNote.slug) === root._slugOfKey(oldKey)))) {
            // Solo identidad: el cuerpo del editor se conserva tal cual (el .txt
            // puede empezar con "---" y el parse md lo recortaría de la vista).
            // El dict ya tiene la entrada parseada para grilla/búsqueda.
            root.activeNote.key = newKey;
            root.activeNote.slug = newSlug;
            root.activeNote.id = newSlug;
            root.activeNote.format = "md";
            root.activeNote.fileName = newFileName;
            root.activeNote.filePath = newPath;
        }
        if (!fileScannerProc.running) fileScannerProc.running = true;
        root._rebuildNotes();
        if (typeof cb === "function") cb(newKey, true);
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
        stateDirProc.command = ["mkdir", "-p", root.statePath.substring(0, root.statePath.lastIndexOf("/"))];
        stateDirProc.running = true;
        imageProbeDebounce.restart();
    }

    Component.onDestruction: {
        root.flushPendingSave();
    }
}
