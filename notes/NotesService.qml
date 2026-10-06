pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0

Singleton {
    id: root

    // ── Estado reactivo ───────────────────────────────────────────────────
    property var  notes: []
    property bool loading: false
    property string searchQuery: ""
    property var  activeNote: null
    property bool isEditing: false

    readonly property string notesDir: NotesConfig.resolveNotesDir()
    readonly property string backendScript: Quickshell.shellDir.toString().replace("file://", "") + "/notes/notes_backend.py"

    signal notesRefreshed()
    signal noteSaved(var note)
    signal noteDeleted(string slug)
    signal imagePasted(string markdownTag)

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

    // ── Escaneo asíncrono con Process ─────────────────────────────────────
    Process {
        id: scanProc
        command: ["python3", root.backendScript, "scan", root.notesDir]
        running: false

        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false;
                var raw = text.trim();
                if (raw === "") return;
                try {
                    var parsed = JSON.parse(raw);
                    if (Array.isArray(parsed)) {
                        root.notes = parsed;
                        root.notesRefreshed();
                    }
                } catch (e) {
                    console.log("[NotesService] Error parseando notas:", e);
                }
            }
        }
    }

    // ── Guardado asíncrono ────────────────────────────────────────────────
    Process {
        id: saveProc
        property var pendingCallback: null
        running: false

        stdout: StdioCollector {
            onStreamFinished: {
                root.refresh();
                if (typeof saveProc.pendingCallback === "function") {
                    saveProc.pendingCallback();
                    saveProc.pendingCallback = null;
                }
            }
        }
    }

    // ── Eliminación asíncrono ─────────────────────────────────────────────
    Process {
        id: deleteProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                root.refresh();
            }
        }
    }

    // ── Pegado de imagen de portapapeles ──────────────────────────────────
    Process {
        id: pasteImgProc
        property var pendingCallback: null
        running: false

        stdout: StdioCollector {
            onStreamFinished: {
                var raw = text.trim();
                if (raw === "") return;
                try {
                    var res = JSON.parse(raw);
                    if (res && res.ok && res.markdownTag) {
                        root.imagePasted(res.markdownTag);
                        if (typeof pasteImgProc.pendingCallback === "function") {
                            pasteImgProc.pendingCallback(res.markdownTag);
                            pasteImgProc.pendingCallback = null;
                        }
                    }
                } catch (e) {
                    console.log("[NotesService] Error al pegar imagen:", e);
                }
            }
        }
    }

    // ── Métodos públicos ──────────────────────────────────────────────────
    function refresh() {
        if (scanProc.running) return;
        root.loading = true;
        scanProc.command = ["python3", root.backendScript, "scan", root.notesDir];
        scanProc.running = true;
    }

    function saveNote(noteData, callback) {
        if (saveProc.running) return;
        saveProc.pendingCallback = callback || null;
        var payload = JSON.stringify(noteData);
        saveProc.command = ["python3", root.backendScript, "save", root.notesDir, payload];
        saveProc.running = true;
    }

    function createNote(type, initialTitle) {
        var t = type || NotesConfig.defaultNoteType || "text";
        var title = initialTitle || (t === "list" ? "Nueva lista de tareas" : "Nueva nota");
        var subtitle = t === "list" ? "Lista interactiva" : "Nota rápida";
        var content = t === "list"
            ? "- [ ] Primera tarea\n- [ ] Segunda tarea\n- [ ] Tercera tarea"
            : "Escribe aquí el contenido de tu nota...";

        var noteObj = {
            "title": title,
            "subtitle": subtitle,
            "type": t,
            "content": content,
            "body": content,
            "pinned": false,
            "isFolderNote": false
        };

        saveNote(noteObj, function() {
            // Abrir automáticamente la nota creada
            var slug = title.toLowerCase().replace(/[^\w\s-]/g, "").replace(/[\s_-]+/g, "_").substring(0, 40);
            openNoteBySlug(slug);
        });
    }

    function deleteNote(slug) {
        if (!slug || deleteProc.running) return;
        if (root.activeNote && root.activeNote.slug === slug) {
            root.activeNote = null;
            root.isEditing = false;
        }
        deleteProc.command = ["python3", root.backendScript, "delete", root.notesDir, slug];
        deleteProc.running = true;
    }

    function togglePin(note) {
        if (!note) return;
        var updated = Object.assign({}, note, {
            pinned: !note.pinned,
            body: note.content
        });
        saveNote(updated);
    }

    function pasteImage(slug, callback) {
        if (pasteImgProc.running) return;
        pasteImgProc.pendingCallback = callback || null;
        pasteImgProc.command = ["python3", root.backendScript, "paste_image", root.notesDir, slug];
        pasteImgProc.running = true;
    }

    function openNote(note) {
        root.activeNote = note;
        root.isEditing = true;
    }

    function closeNote() {
        root.activeNote = null;
        root.isEditing = false;
    }

    function openNoteBySlug(slug) {
        for (var i = 0; i < root.notes.length; i++) {
            if (root.notes[i].slug === slug || root.notes[i].id === slug) {
                openNote(root.notes[i]);
                return;
            }
        }
    }

    // ── Recarga cuando cambia la carpeta configurada ──────────────────────
    Connections {
        target: NotesConfig
        function onNotesDirChanged() {
            root.refresh();
        }
    }

    Component.onCompleted: {
        root.refresh();
    }
}
