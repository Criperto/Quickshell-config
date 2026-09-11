import QtQuick

QtObject {
    id: root

    required property var stateRef
    property int maxStackDepth: 30
    property var undoStack: []
    property var redoStack: []
    property bool isRestoring: false
    property string lastSavedSnapshotStr: ""

    readonly property bool canUndo: undoStack.length > 0
    readonly property bool canRedo: redoStack.length > 0
    readonly property int undoCount: undoStack.length
    readonly property int redoCount: redoStack.length

    function createSnapshot() {
        if (!stateRef) return null
        return {
            objects: JSON.parse(JSON.stringify(stateRef.objects || [])),
            selectedObjectId: stateRef.selectedObjectId || "",
            selectedObjectIds: (stateRef.selectedObjectIds || []).slice()
        }
    }

    function pushSnapshot() {
        if (isRestoring || !stateRef) return
        if (debounceTimer.running) debounceTimer.stop()

        var snap = createSnapshot()
        if (!snap) return
        var snapStr = JSON.stringify(snap)
        if (snapStr === lastSavedSnapshotStr) return

        var u = undoStack.slice()
        u.push(snap)
        if (u.length > maxStackDepth) {
            u.shift()
        }
        undoStack = u
        redoStack = []
        lastSavedSnapshotStr = snapStr
    }

    function pushSnapshotDebounced() {
        if (isRestoring || !stateRef) return
        debounceTimer.restart()
    }

    Timer {
        id: debounceTimer
        interval: 400
        repeat: false
        onTriggered: root.pushSnapshot()
    }

    function undo() {
        if (!canUndo || !stateRef || isRestoring) return
        if (debounceTimer.running) debounceTimer.stop()

        var currentSnap = createSnapshot()
        var u = undoStack.slice()
        var prevSnap = u.pop()
        undoStack = u

        var r = redoStack.slice()
        r.push(currentSnap)
        redoStack = r

        lastSavedSnapshotStr = JSON.stringify(prevSnap)
        applySnapshot(prevSnap)
    }

    function redo() {
        if (!canRedo || !stateRef || isRestoring) return
        if (debounceTimer.running) debounceTimer.stop()

        var currentSnap = createSnapshot()
        var r = redoStack.slice()
        var nextSnap = r.pop()
        redoStack = r

        var u = undoStack.slice()
        u.push(currentSnap)
        undoStack = u

        lastSavedSnapshotStr = JSON.stringify(nextSnap)
        applySnapshot(nextSnap)
    }

    function applySnapshot(snap) {
        if (!snap || !stateRef) return
        isRestoring = true
        stateRef.objects = JSON.parse(JSON.stringify(snap.objects || []))
        stateRef.selectedObjectId = snap.selectedObjectId || ""
        stateRef.selectedObjectIds = (snap.selectedObjectIds || []).slice()
        stateRef.syncFromSelectedObject()
        stateRef.commitObjectsNow()
        isRestoring = false
    }

    function clear() {
        if (debounceTimer.running) debounceTimer.stop()
        undoStack = []
        redoStack = []
        lastSavedSnapshotStr = ""
    }
}
