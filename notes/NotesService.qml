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

    readonly property string notesDir: NotesConfig.resolveNotesDir()

    signal notesRefreshed()
    signal noteSaved(var note)
    signal noteDeleted(string slug)
    signal imagePasted(string markdownTag)

    // Diccionario interno de notas indexadas por slug para O(1) lookups
    property var _notesDict: ({})

    // ── Notas filtradas por búsqueda reactiva ─────────────────────────────
    readonly property var filteredNotes: {
        var q = (root.searchQuery || "").trim().toLowerCase();
        if (q === "") return root.notes;

        var tokens = q.split(/\s+/).filter(t => t.length > 0);
        return root.notes.filter(note => {
            var hay = ((note.title || "") + " " + (note.subtitle || "") + " " + (note.fileName || "") + " " + (note.content || "")).toLowerCase();
            return tokens.every(tok => hay.indexOf(tok) !== -1);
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
        showDirs: true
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
            required property bool fileIsDir
            required property date fileModified

            // Si es carpeta, busca el archivo .md dentro de la carpeta
            readonly property string resolvedTarget: fileIsDir ? (filePath + "/" + fileName + ".md") : filePath

            path: resolvedTarget
            preload: true
            watchChanges: true
            printErrors: false

            onLoaded: {
                root._onNoteContentLoaded(fileName, filePath, fileIsDir, fileModified, text());
            }

            onFileChanged: {
                root._onNoteContentLoaded(fileName, filePath, fileIsDir, fileModified, text());
            }

            Component.onDestruction: {
                var slug = fileName.replace(/\.md$/i, "");
                root._onNoteRemoved(slug);
            }
        }
    }

    // ── Lector / Escritor atómico de archivos ─────────────────────────────
    FileView {
        id: noteWriter
        atomicWrites: true
        printErrors: false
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
                console.warn("[NotesService] Error al capturar imagen del portapapeles (wl-paste código " + exitCode + ")");
            }
        }

        Component.onDestruction: {
            running = false;
        }
    }

    // ── Manejo interno de eventos de archivo ──────────────────────────────
    function _onNoteContentLoaded(fileName, filePath, fileIsDir, fileModified, content) {
        if (!fileName) return;
        var parsed = MD.parseNote(fileName, filePath, fileIsDir, content);
        root._notesDict[parsed.slug] = parsed;

        // Si la nota activa es esta misma nota y NO estamos editándola activamente:
        if (root.activeNote && (root.activeNote.slug === parsed.slug || root.activeNote.id === parsed.id)) {
            if (!root.isEditing) {
                console.log("[NotesService] Sincronizando nota activa desde disco:", parsed.slug);
                root.activeNote = parsed;
            }
        }

        rebuildDebounce.restart();
    }

    function _onNoteRemoved(slug) {
        if (!slug) return;
        console.log("[NotesService] Archivo removido detectado:", slug);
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
        console.log("[NotesService] Lista de notas actualizada en memoria (total:", arr.length, ")");
        root.notesRefreshed();
    }

    // ── Métodos públicos CRUD ─────────────────────────────────────────────
    function refresh() {
        console.log("[NotesService - refresh] Refrescando directorio de notas:", root.notesDir);
        folderModel.folder = "";
        folderModel.folder = "file://" + root.notesDir;
    }

    function saveNote(noteData, callback) {
        if (!noteData) return;
        var slug = noteData.slug || MD.slugify(noteData.title);
        var targetPath = noteData.filePath;
        var isFolder = !!noteData.isFolderNote;

        if (!targetPath || targetPath === "") {
            targetPath = root.notesDir + "/" + slug + ".md";
        }

        var body = (noteData.body !== undefined && noteData.body !== null) ? noteData.body : (noteData.content || "");
        var serialized = MD.serializeNote(noteData, body);

        console.log("[NotesService - saveNote] Guardando archivo en disco:", targetPath, "(bytes:", serialized.length, ")");
        noteWriter.path = targetPath;
        noteWriter.setText(serialized);

        // Actualización inmediata del cache en memoria
        var fileName = noteData.fileName || (slug + ".md");
        var parsed = MD.parseNote(fileName, targetPath, isFolder, serialized);
        parsed._draftDirty = false;
        root._notesDict[slug] = parsed;

        root._rebuildNotes();
        root.noteSaved(parsed);
        console.log("[NotesService - saveNote] Nota guardada exitosamente:", slug);

        if (typeof callback === "function") callback(parsed);
    }

    function updateDraft(slug, data) {
        if (!slug || !data) return;
        var note = root._notesDict[slug];
        if (note) {
            if (data.title !== undefined) note.title = data.title;
            if (data.subtitle !== undefined) note.subtitle = data.subtitle;
            if (data.content !== undefined) {
                note.content = data.content;
                note.body = data.content;
                note.preview = data.content.substring(0, 350).trim();
            }
            if (data.pinned !== undefined) note.pinned = data.pinned;
            note._draftDirty = true;
            console.log("[NotesService - RAM] Borrador sincronizado en memoria para:", slug);
        }
    }

    function flushDraft(slug, callback) {
        if (!slug) return;
        var note = root._notesDict[slug];
        if (note && note._draftDirty) {
            console.log("[NotesService - flushDraft] Persistiendo borrador de RAM a disco para:", slug);
            saveNote(note, callback);
        } else if (typeof callback === "function") {
            callback(note);
        }
    }

    function createNote(type, initialTitle) {
        var t = type || NotesConfig.defaultNoteType || "text";
        var title = initialTitle || (t === "list" ? "Nueva lista de tareas" : "Nueva nota");
        var subtitle = t === "list" ? "Lista interactiva" : "Nota rápida";
        var content = t === "list"
            ? "- [ ] Primera tarea\n- [ ] Segunda tarea\n- [ ] Tercera tarea"
            : "Escribe aquí el contenido de tu nota...";

        var slug = MD.slugify(title);
        var baseSlug = slug;
        var counter = 1;
        while (root._notesDict[slug]) {
            slug = baseSlug + "_" + counter;
            counter++;
        }

        var targetFile = root.notesDir + "/" + slug + ".md";
        console.log("[NotesService - createNote] Creando nueva nota tipo:", t, "slug:", slug, "ruta:", targetFile);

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
            console.log("[NotesService - createNote] Nota persistida, abriendo editor para:", slug);
            openNote(saved || noteObj);
        });
    }

    function deleteNote(slug) {
        if (!slug) return;
        console.log("[NotesService - deleteNote] Solicitud para borrar nota slug:", slug);

        if (root.activeNote && (root.activeNote.slug === slug || root.activeNote.id === slug)) {
            console.log("[NotesService - deleteNote] Cerrando editor antes de borrar");
            root.closeNote();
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
            console.warn("[NotesService - deleteNote] No se encontró la nota para borrar:", slug);
            return;
        }

        var targetPath = note.isFolderNote ? note.baseFolder : note.filePath;
        console.log("[NotesService - deleteNote] Eliminando archivo de disco:", targetPath);

        // Papelera de reciclaje segura del sistema con fallback garantizado a rm -rf
        Quickshell.execDetached(["bash", "-c", "gio trash -f '" + targetPath + "' 2>/dev/null || rm -rf '" + targetPath + "'"]);

        delete root._notesDict[slug];
        root._rebuildNotes();
        root.noteDeleted(slug);
        console.log("[NotesService - deleteNote] Nota borrada con éxito:", slug);
    }

    function togglePin(note) {
        if (!note) return;
        console.log("[NotesService - togglePin] Alternando pin para:", note.slug, "nuevo estado:", !note.pinned);
        var updated = Object.assign({}, note, {
            pinned: !note.pinned,
            body: note.content || note.body || ""
        });
        saveNote(updated);
    }

    function pasteImage(slug, callback) {
        if (pasteImgProc.running || !slug) return;

        var note = root._notesDict[slug];
        var targetFolder = root.notesDir + "/" + slug;
        var assetsDir = targetFolder + "/assets";
        var timestamp = new Date().toISOString().replace(/[-:T.]/g, "").substring(0, 14);
        var imgName = "img_" + timestamp + ".png";
        var imgPath = assetsDir + "/" + imgName;
        var relTag = "![imagen](assets/" + imgName + ")";

        pasteImgProc.pendingCallback = callback || null;
        pasteImgProc.pendingTag = relTag;

        var standaloneFile = root.notesDir + "/" + slug + ".md";
        var destFile = targetFolder + "/" + slug + ".md";

        pasteImgProc.command = ["bash", "-c",
            "mkdir -p '" + assetsDir + "' && " +
            "if [ -f '" + standaloneFile + "' ] && [ ! -f '" + destFile + "' ]; then mv '" + standaloneFile + "' '" + destFile + "'; fi && " +
            "wl-paste --type image/png > '" + imgPath + "'"
        ];
        pasteImgProc.running = true;
    }

    function openNote(note) {
        console.log("[NotesService - openNote] Abriendo nota en editor:", note ? (note.slug || note.title) : "null");
        root.activeNote = note;
        root.isEditing = true;
    }

    function closeNote() {
        if (root.activeNote && root.activeNote.slug) {
            flushDraft(root.activeNote.slug);
        }
        console.log("[NotesService - closeNote] Cerrando editor de notas");
        root.activeNote = null;
        root.isEditing = false;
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
}
