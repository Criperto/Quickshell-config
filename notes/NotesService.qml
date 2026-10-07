pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Qt.labs.folderlistmodel 2.16
import quickshell 1.0
import "MarkdownParser.js" as MD

Singleton {
    id: root

    // ── Estado reactivo público ───────────────────────────────────────────
    property var  notes: []
    property bool loading: false
    property string searchQuery: ""
    property var  activeNote: null
    property bool isEditing: false
    property bool debug: false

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

    // Hash de contenido en disco para detectar cambios externos (P0-5)
    property var _lastContentHash: ({})

    // Slugs en proceso de eliminación para evitar guardar notas que se están borrando (P0-6)
    property var _deletingSlugs: ({})

    signal notesRefreshed()
    signal noteSaved(var note)
    signal noteDeleted(string slug)
    signal imagePasted(string markdownTag)
    signal externalConflictDetected(string slug, string diskContent)

    // Diccionario interno de notas indexadas por slug para O(1) lookups
    property var _notesDict: ({})

    // ── Notas filtradas por búsqueda reactiva normalizada ─────────────────
    readonly property var filteredNotes: {
        var q = (root.searchQuery || "").trim();
        if (q === "") return root.notes;

        var normalizedQuery = MD.normalizeSearchText(q);
        var tokens = normalizedQuery.split(/\s+/).filter(t => t.length > 0);
        return root.notes.filter(note => {
            var blob = note.searchBlob || MD.normalizeSearchText((note.title || "") + " " + (note.subtitle || "") + " " + (note.body || ""));
            return tokens.every(tok => blob.indexOf(tok) !== -1);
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
        }
    }

    // ── Modelo nativo de sistema de archivos (C++ Qt) ─────────────────────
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
            }
        }
    }

    // ── Instanciador reactivo de FileView por cada archivo/carpeta ────────
    Instantiator {
        id: notesInstantiator
        model: folderModel

        delegate: FileView {
            id: noteFv
            required property string fileName
            required property string filePath
            required property date fileModified

            path: filePath
            preload: true
            watchChanges: true
            printErrors: false

            onLoaded: {
                root._onNoteContentLoaded(fileName, filePath, false, fileModified, text());
            }

            onFileChanged: {
                root._onNoteContentLoaded(fileName, filePath, false, fileModified, text());
            }

            Component.onDestruction: {
                var slug = fileName.replace(/\.md$/i, "");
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
            root._onWriterSaved();
        }

        onSaveFailed: error => {
            root._onWriterSaveFailed(error);
        }
    }

    // Proceso seguro de renombrado atómico con Process (P0-3)
    Process {
        id: renameProc
        property string pendingOldSlug: ""
        property string pendingNewSlug: ""
        property string pendingNewTitle: ""
        property var pendingCallback: null

        onExited: exitCode => {
            var oldS = renameProc.pendingOldSlug;
            var newS = renameProc.pendingNewSlug;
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
                    existing.fileName = newS + ".md";
                    existing.filePath = root.notesDir + "/" + newS + ".md";
                    if (newT) existing.title = newT;
                    root._notesDict[newS] = existing;
                }
                if (root.activeNote && (root.activeNote.slug === oldS || root.activeNote.id === oldS)) {
                    if (existing) root.activeNote = existing;
                }
                root._rebuildNotes();
                if (typeof cb === "function") cb(newS);
            } else {
                console.warn("[NotesService - renameNote] Error al renombrar con mv código:", exitCode);
                if (typeof cb === "function") cb(oldS);
            }
        }
    }

    // Proceso seguro de eliminación a papelera (P0-6)
    Process {
        id: trashProc
        property string pendingSlug: ""
        property string pendingPath: ""

        onExited: exitCode => {
            var slug = trashProc.pendingSlug;
            var path = trashProc.pendingPath;
            trashProc.pendingSlug = "";
            trashProc.pendingPath = "";

            if (exitCode === 0) {
                root.log("[NotesService - deleteNote] gio trash exitoso para:", slug);
                root._finalizeDeletion(slug);
            } else {
                root.log("[NotesService - deleteNote] gio trash falló, usando fallback local a .trash/");
                var ts = Date.now();
                var fallbackDest = root.notesDir + "/.trash/" + slug + "_" + ts + ".md";
                fallbackTrashProc.pendingSlug = slug;
                fallbackTrashProc.command = ["mv", path, fallbackDest];
                fallbackTrashProc.running = true;
            }
        }
    }

    Process {
        id: fallbackTrashProc
        property string pendingSlug: ""
        onExited: exitCode => {
            var slug = fallbackTrashProc.pendingSlug;
            fallbackTrashProc.pendingSlug = "";
            root._finalizeDeletion(slug);
        }
    }

    // ── Subproceso directo de captura de imagen del portapapeles ──────────
    Process {
        id: pasteImgProc
        property var pendingCallback: null
        property string pendingTag: ""
        running: false

        onExited: exitCode => {
            if (exitCode === 0) {
                root.imagePasted(pasteImgProc.pendingTag);
                if (typeof pasteImgProc.pendingCallback === "function") {
                    pasteImgProc.pendingCallback(pasteImgProc.pendingTag);
                    pasteImgProc.pendingCallback = null;
                }
            } else {
                root.log("[NotesService] No se encontró imagen en portapapeles o error (wl-paste código " + exitCode + ")");
                if (typeof pasteImgProc.pendingCallback === "function") {
                    pasteImgProc.pendingCallback(null);
                    pasteImgProc.pendingCallback = null;
                }
            }
        }

        Component.onDestruction: {
            running = false;
        }
    }

    function _contentHash(str) {
        if (!str) return "0";
        var h = 0;
        for (var i = 0; i < str.length; i++) {
            h = ((h << 5) - h) + str.charCodeAt(i);
            h |= 0;
        }
        return h.toString();
    }

    // ── Manejo interno de eventos de archivo (P0-5) ────────────────────────
    function _onNoteContentLoaded(fileName, filePath, fileIsDir, fileModified, content) {
        if (!fileName) return;
        var slug = fileName.replace(/\.md$/i, "");
        if (root._deletingSlugs[slug]) return;

        var contentHash = _contentHash(content);
        var lastKnownHash = root._lastContentHash[slug];

        var parsed = MD.parseNote(fileName, filePath, fileIsDir, content);
        root._notesDict[parsed.slug] = parsed;

        if (root.activeNote && (root.activeNote.slug === parsed.slug || root.activeNote.id === parsed.id)) {
            if (lastKnownHash !== undefined && contentHash === lastKnownHash) {
                // Eco de guardado propio, no emitir conflicto ni recarga
            } else if (lastKnownHash !== undefined && contentHash !== lastKnownHash) {
                if (root.isEditing) {
                    if (root.saveState === "dirty") {
                        root.saveState = "conflict";
                        root.externalConflictDetected(parsed.slug, content);
                    } else {
                        root.activeNote = parsed;
                        root._lastContentHash[slug] = contentHash;
                    }
                } else {
                    root.activeNote = parsed;
                    root._lastContentHash[slug] = contentHash;
                }
            } else {
                root._lastContentHash[slug] = contentHash;
                if (!root.isEditing) {
                    root.activeNote = parsed;
                }
            }
        } else {
            root._lastContentHash[slug] = contentHash;
        }

        rebuildDebounce.restart();
    }

    function _onNoteRemoved(slug) {
        if (!slug) return;
        root.log("[NotesService] Archivo removido detectado:", slug);
        if (root._notesDict[slug]) {
            delete root._notesDict[slug];
            rebuildDebounce.restart();
        }
    }

    Timer {
        id: rebuildDebounce
        interval: 35
        repeat: false
        onTriggered: root._rebuildNotes()
    }

    function _rebuildNotes() {
        var arr = [];
        for (var k in root._notesDict) {
            if (root._deletingSlugs && root._deletingSlugs[k]) continue;
            arr.push(root._notesDict[k]);
        }

        // Ordenar: fijadas primero, luego por fecha descendente
        arr.sort(function(a, b) {
            if (a.pinned !== b.pinned) return a.pinned ? -1 : 1;
            var dateA = a.modified || a.created || "";
            var dateB = b.modified || b.created || "";
            return dateB.localeCompare(dateA);
        });

        root.notes = arr;
        root.loading = false;
        root.log("[NotesService] Lista de notas actualizada en memoria (total:", arr.length, ")");
        root.notesRefreshed();
    }

    // ── Métodos públicos CRUD ─────────────────────────────────────────────
    function refresh() {
        root.log("[NotesService - refresh] Refrescando directorio de notas:", root.notesDir);
        folderModel.folder = "";
        folderModel.folder = "file://" + root.notesDir;
    }

    // ── Generación de slug único garantizado sin colisiones (P0-2) ───────
    function _uniqueSlug(base, excludeId) {
        var slug = base || "nota";
        if (root._notesDict[slug] && slug !== excludeId) {
            var counter = 2;
            while (root._notesDict[slug + "_" + counter] && (slug + "_" + counter) !== excludeId) {
                counter++;
            }
            return slug + "_" + counter;
        }
        return slug;
    }

    // ── Cola serial de escritura a disco (P0-7) ───────────────────────────
    function _enqueueWrite(item) {
        root._saveQueue.push(item);
        if (!root._isWriting) {
            root._processNextWrite();
        }
    }

    function _processNextWrite() {
        if (root._saveQueue.length === 0) {
            root._isWriting = false;
            root._currentWriteItem = null;
            if (root.saveState === "saving") {
                root.saveState = "saved";
            }
            return;
        }

        root._isWriting = true;
        root.saveState = "saving";
        root._currentWriteItem = root._saveQueue.shift();

        var targetSlug = root._currentWriteItem.slug;
        var serialized = root._currentWriteItem.serialized;
        root._lastContentHash[targetSlug] = _contentHash(serialized);

        noteWriter.path = root._currentWriteItem.targetPath;
        noteWriter.setText(serialized);
    }

    function _onWriterSaved() {
        var item = root._currentWriteItem;
        root.log("[NotesService] Escritura completada exitosamente:", item ? item.targetPath : "");
        if (item) {
            if (typeof item.callback === "function") {
                item.callback(item.parsed);
            }
            root.noteSaved(item.parsed);
        }
        _processNextWrite();
    }

    function _onWriterSaveFailed(error) {
        var item = root._currentWriteItem;
        console.error("[NotesService] Error al guardar archivo en disco:", item ? item.targetPath : "", "error:", error);
        root.saveState = "error";
        root.saveErrorMessage = "Error al guardar: " + error;
        if (item && typeof item.callback === "function") {
            item.callback(null, error);
        }
        _processNextWrite();
    }

    function saveNote(noteData, callback) {
        if (!noteData) return;
        var slug = noteData.slug || noteData.id || "nota";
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
        root._notesDict[slug] = parsed;

        if (root.activeNote && (root.activeNote.slug === slug || root.activeNote.id === slug)) {
            Object.assign(root.activeNote, parsed);
        }

        root._rebuildNotes();

        root.log("[NotesService - saveNote] Encolando guardado en disco:", targetPath);
        _enqueueWrite({
            slug: slug,
            targetPath: targetPath,
            serialized: serialized,
            parsed: parsed,
            callback: callback
        });
    }

    // ── Guardado en cola en segundo plano con persistencia garantizada ────
    property var _pendingSave: null
    property string _pendingSlug: ""
    property var _pendingCallback: null

    Timer {
        id: saveDebounceTimer
        interval: 400
        repeat: false
        onTriggered: root.flushPendingSave()
    }

    function queueSave(slug, data, callback) {
        if (!slug || !data || root._deletingSlugs[slug]) return;
        var existing = root._notesDict[slug] || root.activeNote || {};
        var updated = Object.assign({}, existing, data);

        if (data.title !== undefined) updated.title = data.title;
        if (data.subtitle !== undefined) updated.subtitle = data.subtitle;
        if (data.content !== undefined) {
            updated.content = data.content;
            updated.body = data.content;
            updated.preview = MD.getCleanPreview(data.content);
        }
        if (data.pinned !== undefined) updated.pinned = data.pinned;
        updated.modified = new Date().toISOString().replace("T", " ").substring(0, 19);

        root._notesDict[slug] = updated;

        if (root.activeNote && (root.activeNote.slug === slug || root.activeNote.id === slug)) {
            Object.assign(root.activeNote, updated);
        }

        root.saveState = "dirty";

        root._pendingSlug = slug;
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

        root.log("[NotesService - flushPendingSave] Escribiendo cambios pendientes para:", toSave.slug);
        root.saveNote(toSave, cb);
    }

    function renameNote(oldSlug, newTitle, callback) {
        if (!oldSlug || renameProc.running) {
            if (typeof callback === "function") callback(oldSlug);
            return;
        }

        root.flushPendingSave();

        var titleSlug = MD.slugify(newTitle);
        var targetSlug = _uniqueSlug(titleSlug, oldSlug);

        if (targetSlug === oldSlug) {
            if (typeof callback === "function") callback(oldSlug);
            return;
        }

        var oldPath = root.notesDir + "/" + oldSlug + ".md";
        var newPath = root.notesDir + "/" + targetSlug + ".md";

        renameProc.pendingOldSlug = oldSlug;
        renameProc.pendingNewSlug = targetSlug;
        renameProc.pendingNewTitle = newTitle;
        renameProc.pendingCallback = callback;
        renameProc.command = ["mv", oldPath, newPath];
        renameProc.running = true;
    }

    function getNote(slug) {
        if (!slug) return null;
        return root._notesDict[slug] || null;
    }

    function createNote(type, initialTitle) {
        var t = type || NotesConfig.defaultNoteType || "text";
        var title = initialTitle || (t === "list" ? "Nueva lista de tareas" : "Nueva nota");
        var subtitle = t === "list" ? "Lista interactiva" : "Nota rápida";
        var content = t === "list"
            ? "- [ ] Primera tarea\n- [ ] Segunda tarea\n- [ ] Tercera tarea"
            : "Escribe aquí el contenido de tu nota...";

        var baseSlug = MD.slugify(title);
        var slug = _uniqueSlug(baseSlug, null);

        var targetFile = root.notesDir + "/" + slug + ".md";
        root.log("[NotesService - createNote] Creando nueva nota tipo:", t, "slug:", slug, "ruta:", targetFile);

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
            "content": content,
            "body": content
        };

        saveNote(noteObj, function(saved) {
            root.log("[NotesService - createNote] Nota persistida, abriendo editor para:", slug);
            openNote(saved || noteObj);
        });
    }

    function deleteNote(slug) {
        if (!slug) return;
        root.log("[NotesService - deleteNote] Solicitud para borrar nota slug:", slug);

        root._deletingSlugs[slug] = true;
        if (root._pendingSlug === slug) {
            root._pendingSave = null;
            root._pendingSlug = "";
            root._pendingCallback = null;
        }

        if (root.activeNote && (root.activeNote.slug === slug || root.activeNote.id === slug)) {
            root.log("[NotesService - deleteNote] Cerrando editor antes de borrar");
            root.activeNote = null;
            root.isEditing = false;
        }

        var note = root._notesDict[slug];
        if (!note) {
            for (var k in root._notesDict) {
                if (root._notesDict[k].id === slug || root._notesDict[k].slug === slug) {
                    note = root._notesDict[k];
                    break;
                }
            }
        }
        if (!note) {
            delete root._deletingSlugs[slug];
            return;
        }

        var targetPath = note.isFolderNote ? note.baseFolder : note.filePath;
        root.log("[NotesService - deleteNote] Eliminando archivo a papelera:", targetPath);

        trashProc.pendingSlug = slug;
        trashProc.pendingPath = targetPath;
        trashProc.command = ["gio", "trash", targetPath];
        trashProc.running = true;
    }

    function _finalizeDeletion(slug) {
        delete root._notesDict[slug];
        delete root._deletingSlugs[slug];
        delete root._lastContentHash[slug];
        root._rebuildNotes();
        root.noteDeleted(slug);
        root.log("[NotesService - deleteNote] Nota eliminada con éxito:", slug);
    }

    function prepareToQuit() {
        flushPendingSave();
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
        if (pasteImgProc.running || !slug) return;

        var assetsDir = root.notesDir + "/assets";
        var timestamp = new Date().toISOString().replace(/[-:T.]/g, "").substring(0, 14);
        var imgName = slug + "_clip_" + timestamp + ".png";
        var imgPath = assetsDir + "/" + imgName;
        var relTag = "assets/" + imgName;

        pasteImgProc.pendingCallback = callback || null;
        pasteImgProc.pendingTag = relTag;
        pasteImgProc.command = ["sh", "-c", 'mkdir -p "$1" && wl-paste --type image/png > "$2"', "_", assetsDir, imgPath];
        pasteImgProc.running = true;
    }

    function openNote(note) {
        root.flushPendingSave();
        root.log("[NotesService - openNote] Abriendo nota en editor:", note ? (note.slug || note.title) : "null");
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
        if (root._notesDict[slug]) {
            openNote(root._notesDict[slug]);
            return;
        }
        for (var i = 0; i < root.notes.length; i++) {
            if (root.notes[i].slug === slug || root.notes[i].id === slug) {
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
