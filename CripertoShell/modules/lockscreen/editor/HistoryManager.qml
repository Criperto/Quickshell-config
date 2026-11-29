import QtQuick
import CripertoShell 1.0

Item {
    id: root

    required property var stateRef
    property int maxStackDepth: 35
    property var undoStack: []
    property var redoStack: []
    property var currentSnapshot: null
    property var savedSnapshot: null
    property var activeTransaction: null
    property bool isRestoring: false
    property string pendingDebounceActionName: I18n.t("lockscreen.editor.actions.modify", "Modify")

    readonly property bool canUndo: undoStack.length > 0 || debounceTimer.running || activeTransaction !== null
    readonly property bool canRedo: redoStack.length > 0
    readonly property bool hasUnsavedChanges: currentSnapshot !== null && savedSnapshot !== null && currentSnapshot.serializedObjects !== savedSnapshot.serializedObjects
    readonly property int undoCount: undoStack.length
    readonly property int redoCount: redoStack.length

    readonly property string lastUndoActionName: (undoStack.length > 0 && undoStack[undoStack.length - 1].actionName) ? undoStack[undoStack.length - 1].actionName : (debounceTimer.running ? pendingDebounceActionName : "")
    readonly property string lastRedoActionName: (redoStack.length > 0 && redoStack[redoStack.length - 1].actionName) ? redoStack[redoStack.length - 1].actionName : ""

    function createSnapshot() {
        if (!stateRef) return null
        return {
            serializedObjects: JSON.stringify(stateRef.objects || []),
            selectedObjectId: stateRef.selectedObjectId || "",
            selectedObjectIds: (stateRef.selectedObjectIds || []).slice()
        }
    }

    function snapshotsEqual(s1, s2) {
        if (!s1 || !s2) return false
        if (s1.selectedObjectId !== s2.selectedObjectId) return false
        var s1Ids = s1.selectedObjectIds || []
        var s2Ids = s2.selectedObjectIds || []
        if (s1Ids.length !== s2Ids.length) return false
        for (var i = 0; i < s1Ids.length; i++) {
            if (s1Ids[i] !== s2Ids[i]) return false
        }
        return s1.serializedObjects === s2.serializedObjects
    }

    // Inicializa el baseline canónico al cargar un preset o iniciar el editor
    function resetHistory() {
        if (debounceTimer.running) debounceTimer.stop()
        activeTransaction = null
        currentSnapshot = createSnapshot()
        savedSnapshot = currentSnapshot
        undoStack = []
        redoStack = []
    }

    function markSaved() {
        savedSnapshot = createSnapshot() || currentSnapshot
    }

    Component.onCompleted: resetHistory()

    // Compatibilidad con invocaciones previas de clear()
    function clear() {
        resetHistory()
    }

    // Transacciones Continuas (Arrastres Gizmo, Sliders, etc.)
    function beginTransaction(actionName) {
        if (isRestoring || !stateRef) return
        if (debounceTimer.running) debounceTimer.stop()

        if (activeTransaction) return

        if (!currentSnapshot) {
            currentSnapshot = createSnapshot()
        }

        activeTransaction = {
            startSnapshot: currentSnapshot,
            actionName: actionName || I18n.t("lockscreen.editor.actions.modify", "Modify")
        }
    }

    function endTransaction() {
        if (isRestoring || !stateRef || !activeTransaction) return

        var newSnap = createSnapshot()
        if (!newSnap) {
            activeTransaction = null
            return
        }

        // Si el estado cambió respecto al inicio de la interacción
        if (!snapshotsEqual(activeTransaction.startSnapshot, newSnap)) {
            var u = undoStack.slice()
            u.push({
                snapshot: activeTransaction.startSnapshot,
                actionName: activeTransaction.actionName
            })
            if (u.length > maxStackDepth) {
                u.shift()
            }
            undoStack = u
            redoStack = []
            currentSnapshot = newSnap
        }

        activeTransaction = null
    }

    function cancelTransaction() {
        if (!activeTransaction || !stateRef) return
        var startSnap = activeTransaction.startSnapshot
        activeTransaction = null
        if (startSnap) {
            applySnapshot(startSnap)
            currentSnapshot = startSnap
        }
    }

    // Acciones Discretas (Crear, Eliminar, Agrupar, Reordenar, etc.)
    function commitAction(actionName) {
        if (isRestoring || !stateRef) return
        if (debounceTimer.running) debounceTimer.stop()

        var newSnap = createSnapshot()
        if (!newSnap) return

        if (!currentSnapshot) {
            currentSnapshot = newSnap
            return
        }

        if (!snapshotsEqual(currentSnapshot, newSnap)) {
            var u = undoStack.slice()
            u.push({
                snapshot: currentSnapshot,
                actionName: actionName || I18n.t("lockscreen.editor.actions.modify", "Modify")
            })
            if (u.length > maxStackDepth) {
                u.shift()
            }
            undoStack = u
            redoStack = []
            currentSnapshot = newSnap
        }
    }

    // Cambios Continuos de Propiedades en Inspector (Debounced)
    function pushSnapshotDebounced(actionName) {
        if (isRestoring || !stateRef) return
        if (activeTransaction) return
        pendingDebounceActionName = actionName || I18n.t("lockscreen.editor.actions.modify_property", "Modify property")
        debounceTimer.restart()
    }

    // Compatibilidad hacia atrás
    function pushSnapshot(actionName) {
        commitAction(actionName || I18n.t("lockscreen.editor.actions.modify", "Modify"))
    }

    Timer {
        id: debounceTimer
        interval: 350
        repeat: false
        onTriggered: {
            if (root.activeTransaction) return
            root.commitAction(root.pendingDebounceActionName)
        }
    }

    // Deshacer / Rehacer
    function undo() {
        if (!canUndo || !stateRef || isRestoring) return
        if (debounceTimer.running) {
            debounceTimer.stop()
            if (typeof stateRef.commitObjectsNow === "function") {
                stateRef.commitObjectsNow()
            }
            commitAction(root.pendingDebounceActionName)
            if (undoStack.length === 0 && !activeTransaction) return
        }

        if (activeTransaction) {
            cancelTransaction()
            return
        }

        var u = undoStack.slice()
        var entry = u.pop()
        undoStack = u

        var r = redoStack.slice()
        r.push({
            snapshot: currentSnapshot ? currentSnapshot : createSnapshot(),
            actionName: entry.actionName || I18n.t("lockscreen.editor.actions.generic_action", "Action")
        })
        redoStack = r

        currentSnapshot = entry.snapshot
        applySnapshot(entry.snapshot)

        if (stateRef && typeof stateRef.notify === "function") {
            var prefix = I18n.t("lockscreen.editor.undone", "Undone: ")
            stateRef.notify(prefix + (entry.actionName || ""), "undo")
        }
    }

    function redo() {
        if (!canRedo || !stateRef || isRestoring) return
        if (debounceTimer.running) debounceTimer.stop()

        var r = redoStack.slice()
        var entry = r.pop()
        redoStack = r

        var u = undoStack.slice()
        u.push({
            snapshot: currentSnapshot ? currentSnapshot : createSnapshot(),
            actionName: entry.actionName || I18n.t("lockscreen.editor.actions.generic_action", "Action")
        })
        undoStack = u

        currentSnapshot = entry.snapshot
        applySnapshot(entry.snapshot)

        if (stateRef && typeof stateRef.notify === "function") {
            var prefix = I18n.t("lockscreen.editor.redone", "Redone: ")
            stateRef.notify(prefix + (entry.actionName || ""), "redo")
        }
    }

    function applySnapshot(snap) {
        if (!snap || !stateRef) return
        isRestoring = true
        try {
            var objs = (typeof snap.serializedObjects === "string")
                ? JSON.parse(snap.serializedObjects)
                : (snap.objects ? JSON.parse(JSON.stringify(snap.objects)) : [])
            stateRef.objects = objs
            stateRef.selectedObjectId = snap.selectedObjectId || ""
            stateRef.selectedObjectIds = (snap.selectedObjectIds || []).slice()
            stateRef.syncFromSelectedObject()
            stateRef.commitObjectsNow()
        } catch (e) {
            console.warn("[HistoryManager] Error restaurando snapshot:", e)
        } finally {
            isRestoring = false
        }
    }
}
