import QtQuick
import CripertoShell 1.0
import "HistoryDiff.js" as HistoryDiff

Item {
    id: root

    required property var stateRef
    property int maxStackDepth: 50
    property var undoStack: []
    property var redoStack: []
    property var _currentObjects: []
    property string _currentSelId: ""
    property var _currentSelIds: []
    property int currentRevision: 0
    property int savedRevision: 0
    property int _nextRevSeq: 1
    property var activeTransaction: null
    property bool isRestoring: false
    property string pendingDebounceActionName: I18n.t("lockscreen.editor.actions.modify", "Modify")

    readonly property bool canUndo: undoStack.length > 0 || debounceTimer.running || activeTransaction !== null
    readonly property bool canRedo: redoStack.length > 0
    readonly property bool hasUnsavedChanges: (currentRevision !== savedRevision) || debounceTimer.running || (activeTransaction !== null)
    readonly property int undoCount: undoStack.length
    readonly property int redoCount: redoStack.length

    readonly property string lastUndoActionName: (undoStack.length > 0 && undoStack[undoStack.length - 1].actionName)
        ? undoStack[undoStack.length - 1].actionName
        : (debounceTimer.running ? pendingDebounceActionName : "")
    readonly property string lastRedoActionName: (redoStack.length > 0 && redoStack[redoStack.length - 1].actionName)
        ? redoStack[redoStack.length - 1].actionName
        : ""

    // Lista unificada para el panel visual de línea de tiempo (Undo + Redo futuros)
    readonly property var timelineEntries: {
        var list = []
        var u = undoStack || []
        for (var i = 0; i < u.length; i++) {
            list.push({
                stackPos: i,
                isFuture: false,
                isCurrent: (i === u.length - 1) && (redoStack.length === 0),
                actionName: u[i].actionName || I18n.t("lockscreen.editor.actions.generic_action", "Action")
            })
        }
        var r = redoStack || []
        for (var j = r.length - 1; j >= 0; j--) {
            list.push({
                stackPos: u.length + (r.length - 1 - j),
                isFuture: true,
                isCurrent: false,
                actionName: r[j].actionName || I18n.t("lockscreen.editor.actions.generic_action", "Action")
            })
        }
        return list
    }

    function _captureSelection() {
        return {
            selectedObjectId: (stateRef && stateRef.selectedObjectId) ? stateRef.selectedObjectId : "",
            selectedObjectIds: (stateRef && stateRef.selectedObjectIds) ? stateRef.selectedObjectIds.slice() : []
        }
    }

    function resetHistory() {
        if (debounceTimer.running) debounceTimer.stop()
        activeTransaction = null
        _currentObjects = HistoryDiff._clone((stateRef && stateRef.objects) ? stateRef.objects : [])
        var sel = _captureSelection()
        _currentSelId = sel.selectedObjectId
        _currentSelIds = sel.selectedObjectIds
        currentRevision = 0
        savedRevision = 0
        _nextRevSeq = 1
        undoStack = []
        redoStack = []
    }

    function markSaved() {
        if (debounceTimer.running) {
            debounceTimer.stop()
            commitAction(pendingDebounceActionName)
        }
        savedRevision = currentRevision
    }

    function markDirty() {
        savedRevision = -1
    }

    Component.onCompleted: resetHistory()

    function clear() {
        resetHistory()
    }

    // Transacciones Continuas (Arrastres Gizmo, Sliders, etc.)
    function beginTransaction(actionName) {
        if (isRestoring || !stateRef) return
        if (debounceTimer.running) {
            debounceTimer.stop()
            commitAction(pendingDebounceActionName)
        }
        if (activeTransaction) return
        activeTransaction = {
            startObjects: HistoryDiff._clone(_currentObjects),
            selBefore: _captureSelection(),
            revBefore: currentRevision,
            actionName: actionName || I18n.t("lockscreen.editor.actions.modify", "Modify")
        }
    }

    function endTransaction() {
        if (isRestoring || !stateRef || !activeTransaction) return
        var tx = activeTransaction
        activeTransaction = null
        var afterObjs = HistoryDiff._clone(stateRef.objects || [])
        var selAfter = _captureSelection()
        var diff = HistoryDiff.computeDiff(tx.startObjects, afterObjs)
        if (!diff.isEmpty) {
            var nextRev = _nextRevSeq++
            var u = undoStack.slice()
            u.push({
                diff: diff,
                actionName: tx.actionName,
                selBefore: tx.selBefore,
                selAfter: selAfter,
                revBefore: tx.revBefore,
                revAfter: nextRev
            })
            if (u.length > maxStackDepth) u.shift()
            undoStack = u
            redoStack = []
            _currentObjects = afterObjs
            _currentSelId = selAfter.selectedObjectId
            _currentSelIds = selAfter.selectedObjectIds
            currentRevision = nextRev
        }
    }

    function cancelTransaction() {
        if (!activeTransaction || !stateRef) return
        var tx = activeTransaction
        activeTransaction = null
        applyObjectsAndSel(tx.startObjects, tx.selBefore)
        _currentObjects = HistoryDiff._clone(tx.startObjects)
        _currentSelId = tx.selBefore.selectedObjectId
        _currentSelIds = tx.selBefore.selectedObjectIds
        currentRevision = tx.revBefore
    }

    // Acciones Discretas con Parche Diferencial
    function commitAction(actionName) {
        if (isRestoring || !stateRef) return
        if (debounceTimer.running) debounceTimer.stop()

        var afterObjs = HistoryDiff._clone(stateRef.objects || [])
        var selAfter = _captureSelection()
        var diff = HistoryDiff.computeDiff(_currentObjects, afterObjs)
        if (!diff.isEmpty) {
            var nextRev = _nextRevSeq++
            var u = undoStack.slice()
            u.push({
                diff: diff,
                actionName: actionName || I18n.t("lockscreen.editor.actions.modify", "Modify"),
                selBefore: { selectedObjectId: _currentSelId, selectedObjectIds: _currentSelIds.slice() },
                selAfter: selAfter,
                revBefore: currentRevision,
                revAfter: nextRev
            })
            if (u.length > maxStackDepth) u.shift()
            undoStack = u
            redoStack = []
            _currentObjects = afterObjs
            _currentSelId = selAfter.selectedObjectId
            _currentSelIds = selAfter.selectedObjectIds
            currentRevision = nextRev
        }
    }

    function pushSnapshotDebounced(actionName) {
        if (isRestoring || !stateRef) return
        if (activeTransaction) return
        pendingDebounceActionName = actionName || I18n.t("lockscreen.editor.actions.modify_property", "Modify property")
        debounceTimer.restart()
    }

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

    function undo(silent) {
        if (!canUndo || !stateRef || isRestoring) return
        if (debounceTimer.running) {
            debounceTimer.stop()
            if (typeof stateRef.commitObjectsNow === "function") stateRef.commitObjectsNow()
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
        r.push(entry)
        redoStack = r

        var prevObjs = HistoryDiff.applyDiff(_currentObjects, entry.diff, false)
        _currentObjects = prevObjs
        _currentSelId = entry.selBefore.selectedObjectId || ""
        _currentSelIds = (entry.selBefore.selectedObjectIds || []).slice()
        currentRevision = entry.revBefore
        applyObjectsAndSel(prevObjs, entry.selBefore)

        if (!silent && stateRef && typeof stateRef.notify === "function") {
            stateRef.notify(I18n.t("lockscreen.editor.undone", "Undone: ") + (entry.actionName || ""), "undo")
        }
    }

    function redo(silent) {
        if (!canRedo || !stateRef || isRestoring) return
        if (debounceTimer.running) debounceTimer.stop()

        var r = redoStack.slice()
        var entry = r.pop()
        redoStack = r

        var u = undoStack.slice()
        u.push(entry)
        undoStack = u

        var nextObjs = HistoryDiff.applyDiff(_currentObjects, entry.diff, true)
        _currentObjects = nextObjs
        _currentSelId = entry.selAfter.selectedObjectId || ""
        _currentSelIds = (entry.selAfter.selectedObjectIds || []).slice()
        currentRevision = entry.revAfter
        applyObjectsAndSel(nextObjs, entry.selAfter)

        if (!silent && stateRef && typeof stateRef.notify === "function") {
            stateRef.notify(I18n.t("lockscreen.editor.redone", "Redone: ") + (entry.actionName || ""), "redo")
        }
    }

    function jumpToTimelineIndex(targetPos) {
        if (isRestoring || !stateRef) return
        var curCount = undoStack.length
        var desiredCount = Math.max(0, Math.min(curCount + redoStack.length, Math.round(targetPos) + 1))
        if (desiredCount === curCount) return
        while (undoStack.length > desiredCount && canUndo) {
            undo(true)
        }
        while (undoStack.length < desiredCount && canRedo) {
            redo(true)
        }
    }

    function applyObjectsAndSel(objs, sel) {
        if (!stateRef) return
        isRestoring = true
        try {
            stateRef.objects = HistoryDiff._clone(objs || [])
            stateRef.selectedObjectId = (sel && sel.selectedObjectId) ? sel.selectedObjectId : ""
            stateRef.selectedObjectIds = (sel && sel.selectedObjectIds) ? sel.selectedObjectIds.slice() : []
            stateRef.syncFromSelectedObject()
            stateRef.commitObjectsNow()
        } catch (e) {
            console.warn("[HistoryManager] Error restaurando diff:", e)
        } finally {
            isRestoring = false
        }
    }
}
