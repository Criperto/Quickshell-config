import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0
import ".."
import "../LockGeometry.js" as LockGeometry
import "EditorFieldMap.js" as EditorFieldMap
import "GroupAndHierarchyOps.js" as GroupAndHierarchyOps
import "TransformAndAlignOps.js" as TransformAndAlignOps
import "ObjectFactory.js" as ObjectFactory
import "SelectionAndClipboardOps.js" as SelectionAndClipboardOps
import "MaskAndDepthOps.js" as MaskAndDepthOps

Item {
    id: root

    // Referencia de pantalla, simulador de resoluciones y contenedor
    property var activeScreen: null
    property string activeScreenName: activeScreen ? (activeScreen.name ?? "") : ""
    readonly property real nativeScreenWidth: activeScreen ? activeScreen.width : (Quickshell.screens && Quickshell.screens.length > 0 ? Quickshell.screens[0].width : 1920)
    readonly property real nativeScreenHeight: activeScreen ? activeScreen.height : (Quickshell.screens && Quickshell.screens.length > 0 ? Quickshell.screens[0].height : 1080)

    property string previewResolutionId: "native"
    property real previewScale: 1.0
    property bool previewRotated: false
    property int customPreviewWidth: 1920
    property int customPreviewHeight: 1080
    readonly property var resolutionPresets: [
        { id: "native",    label: I18n.t("lockscreen.editor.res.native", "Native"), w: 0,    h: 0 },
        { id: "720p",      label: "720p (1280×720)",                               w: 1280, h: 720 },
        { id: "laptop",    label: "Laptop (1366×768)",                             w: 1366, h: 768 },
        { id: "1080p",     label: "1080p (1920×1080)",                           w: 1920, h: 1080 },
        { id: "1440p",     label: "1440p (2560×1440)",                           w: 2560, h: 1440 },
        { id: "4k_1x",     label: "4K (3840×2160)",                              w: 3840, h: 2160 },
        { id: "ultrawide", label: "Ultrawide (3440×1440)",                       w: 3440, h: 1440 },
        { id: "portrait",  label: "Portrait (1080×1920)",                        w: 1080, h: 1920 }
    ]

    readonly property var activeResolutionPreset: {
        if (previewResolutionId === "custom") {
            return {
                id: "custom",
                label: I18n.t("lockscreen.editor.res.custom", "Custom"),
                w: customPreviewWidth,
                h: customPreviewHeight
            }
        }
        for (var i = 0; i < resolutionPresets.length; i++) {
            if (resolutionPresets[i].id === previewResolutionId) return resolutionPresets[i]
        }
        return resolutionPresets[0]
    }

    readonly property real _rawPreviewWidth: {
        if (previewResolutionId === "custom") return Math.max(320, Math.min(7680, customPreviewWidth))
        return (activeResolutionPreset && activeResolutionPreset.w > 0) ? activeResolutionPreset.w : nativeScreenWidth
    }
    readonly property real _rawPreviewHeight: {
        if (previewResolutionId === "custom") return Math.max(320, Math.min(7680, customPreviewHeight))
        return (activeResolutionPreset && activeResolutionPreset.h > 0) ? activeResolutionPreset.h : nativeScreenHeight
    }
    readonly property real basePreviewWidth: previewRotated ? _rawPreviewHeight : _rawPreviewWidth
    readonly property real basePreviewHeight: previewRotated ? _rawPreviewWidth : _rawPreviewHeight
    readonly property bool isSimulatedViewport: previewResolutionId !== "native" || Math.abs(previewScale - 1.0) > 0.005 || previewRotated
    readonly property real displayScale: {
        if (isSimulatedViewport) {
            return Math.max(0.5, Math.min(3.0, Number(previewScale) || 1.0))
        }
        var _mv = (typeof HyprlandEvents !== "undefined") ? HyprlandEvents.monitorsVersion : 0
        var target = activeScreen ? activeScreen : ((Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0] : null)
        var sName = activeScreenName !== "" ? activeScreenName : ((target && target.name) ? target.name : "")
        var hMon = (sName !== "" && typeof HyprlandEvents !== "undefined") ? HyprlandEvents.getMonitor(sName) : null
        return LockGeometry.resolveScreenDisplayScale(target, hMon)
    }

    property real screenWidth: Math.max(320, Math.round(basePreviewWidth / Math.max(0.5, Math.min(3.0, previewScale))))
    property real screenHeight: Math.max(320, Math.round(basePreviewHeight / Math.max(0.5, Math.min(3.0, previewScale))))

    function _fitViewportToPreview(hudW, hudH) {
        if (!isSimulatedViewport) {
            resetZoom()
            return
        }
        var artW = screenWidth
        var artH = screenHeight
        var vpW = (hudW > 0) ? hudW : nativeScreenWidth
        var vpH = (hudH > 0) ? hudH : nativeScreenHeight
        var usableW = Math.max(240, vpW - 580)
        var usableH = Math.max(200, vpH - 110)
        var fitScale = Math.max(0.15, Math.min(1.5, Math.min(usableW / Math.max(1, artW), usableH / Math.max(1, artH)) * 0.92))
        canvasZoom = Number(fitScale.toFixed(3))
        canvasPanX = Math.round((vpW - artW * canvasZoom) * 0.5)
        canvasPanY = Math.round((vpH - 48 - artH * canvasZoom) * 0.5)
    }

    function setPreviewResolution(resId, hudW, hudH) {
        var nextId = resId || "native"
        if (nextId === "native") {
            previewRotated = false
            previewScale = 1.0
        }
        if (previewResolutionId !== nextId) previewResolutionId = nextId
        if (nextId !== "custom" && nextId !== "native" && activeResolutionPreset && activeResolutionPreset.w > 0) {
            customPreviewWidth = activeResolutionPreset.w
            customPreviewHeight = activeResolutionPreset.h
        }
        _fitViewportToPreview(hudW, hudH)
    }

    function setCustomPreviewResolution(w, h, scaleVal, hudW, hudH) {
        var nw = Math.max(320, Math.min(7680, Math.round(Number(w) || customPreviewWidth)))
        var nh = Math.max(320, Math.min(7680, Math.round(Number(h) || customPreviewHeight)))
        customPreviewWidth = nw
        customPreviewHeight = nh
        previewRotated = false
        previewResolutionId = "custom"
        if (scaleVal !== undefined && !isNaN(Number(scaleVal))) {
            previewScale = Math.max(0.5, Math.min(3.0, Number(Number(scaleVal).toFixed(2))))
        }
        _fitViewportToPreview(hudW, hudH)
    }

    function setPreviewScale(scaleVal, hudW, hudH) {
        var ns = Math.max(0.5, Math.min(3.0, Number(Number(scaleVal || 1.0).toFixed(2))))
        if (Math.abs(previewScale - ns) > 0.001) previewScale = ns
        _fitViewportToPreview(hudW, hudH)
    }

    function togglePreviewOrientation(hudW, hudH) {
        if (previewResolutionId === "custom") {
            var tmp = customPreviewWidth
            customPreviewWidth = customPreviewHeight
            customPreviewHeight = tmp
        } else {
            previewRotated = !previewRotated
        }
        _fitViewportToPreview(hudW, hudH)
    }

    function setActiveScreenDirectly(s) {
        if (s && activeScreen !== s) {
            activeScreen = s
        }
    }

    Connections {
        target: Quickshell
        function onScreensChanged() {
            if (root.activeScreen) {
                var found = false
                var scList = Quickshell.screens ?? []
                for (var i = 0; i < scList.length; i++) {
                    if (scList[i] === root.activeScreen || (scList[i].name && root.activeScreen.name && scList[i].name === root.activeScreen.name)) {
                        found = true
                        break
                    }
                }
                if (!found) {
                    root.activeScreen = (scList.length > 0) ? scList[0] : null
                }
            }
        }
    }

    // Propiedades de Selección y Filtros Multi-Pantalla
    property string targetScreen: "all"
    property string targetScreenDesc: ""
    property string focusMode: "always"
    property bool responsiveScale: true
    property string scaleMode: "fitMin"
    property string positionMode: "ratio"
    property real anchorX: 0.5
    property real anchorY: 0.5
    property real anchorOffsetX: 0.0
    property real anchorOffsetY: 0.0
    property string previewFocusFilter: "all" // "all" | "realistic"
    property string layersFilterScreen: "all" // "all" | "<screenName>"
    property var clipboardObjects: []
    property var expressions: ({})
    property string alias: ""
    property var state: ({})
    property var hitbox: ({})
    property var actions: ({})
    property var motion: ({})
    property string selectedMotionProperty: ""
    property int fadeInMs: 150
    property int fadeOutMs: 150
    property int fadeDelayMs: 0
    signal requestEditorFocus()
    signal requestRenameObject(string objId)

    // Rutas del Sistema de Presets
    readonly property string _configDir: {
        var xdg = Quickshell.env("XDG_CONFIG_HOME")
        if (xdg && xdg.trim() !== "") return xdg.trim()
        var home = Quickshell.env("HOME")
        if (home && home.trim() !== "") return home.trim() + "/.config"
        return "/etc/xdg"
    }
    readonly property string presetsDir: root._configDir + "/cripertoshell/presets/lockscreens"
    readonly property string fallbackPresetsDir: root._configDir + "/quickshell/CripertoShell/modules/lockscreen/presets"
    readonly property string lockscreenConfPath: root._configDir + "/cripertoshell/lockscreen.conf"
    property var availablePresets: []
    property string initialPresetOverride: (Quickshell.env("QS_LOCK_EDIT") === "1" || Quickshell.env("LOCK_EDIT") === "1") ? (Quickshell.env("QS_LOCK_PRESET") || Quickshell.env("LOCK_PRESET") || "") : ""
    property string activePresetName: {
        if (initialPresetOverride !== "") return initialPresetOverride
        var txt = ""
        try {
            txt = lockscreenConfFile.text()
        } catch(e) {
            console.warn("[EditorState] Error leyendo activePreset desde lockscreenConfFile:", e)
        }
        if (txt && txt.trim() !== "") {
            var m = txt.match(/^activePreset\s*=\s*([^\r\n#]+)/m)
            if (m && m[1]) {
                var act = m[1].trim().replace(/^['"]|['"]$/g, "")
                if (act !== "") return act
            }
        }
        return (typeof LockscreenConfig !== "undefined" && LockscreenConfig.activePreset) ? LockscreenConfig.activePreset : "default"
    }

    onInitialPresetOverrideChanged: {
        if (initialPresetOverride !== "" && initialPresetOverride !== activePresetName) {
            activePresetName = initialPresetOverride
            loadPreset(initialPresetOverride)
        }
    }

    // Sistema de Historial (Undo / Redo)
    HistoryManager {
        id: historyManager
        stateRef: root
    }

    readonly property alias canUndo: historyManager.canUndo
    readonly property alias canRedo: historyManager.canRedo
    readonly property alias hasUnsavedChanges: historyManager.hasUnsavedChanges
    readonly property alias undoCount: historyManager.undoCount
    readonly property alias redoCount: historyManager.redoCount
    readonly property alias lastUndoActionName: historyManager.lastUndoActionName
    readonly property alias lastRedoActionName: historyManager.lastRedoActionName
    readonly property alias isRestoringHistory: historyManager.isRestoring
    readonly property alias historyTimeline: historyManager.timelineEntries

    function jumpToHistoryStep(idx) {
        historyManager.jumpToTimelineIndex(idx)
    }

    function undo() {
        if (canUndo) {
            historyManager.undo()
        } else {
            notify(I18n.t("lockscreen.editor.no_more_undo", "No more actions to undo"), "warn")
        }
    }
    function redo() {
        if (canRedo) {
            historyManager.redo()
        } else {
            notify(I18n.t("lockscreen.editor.no_more_redo", "No more actions to redo"), "warn")
        }
    }
    function resetHistory() { historyManager.resetHistory() }
    function markPresetSaved() { historyManager.markSaved() }
    function markPresetDirty() { historyManager.markDirty() }
    function beginTransaction(actionName) { historyManager.beginTransaction(actionName) }
    function endTransaction() { historyManager.endTransaction() }
    function cancelTransaction() { historyManager.cancelTransaction() }
    function commitAction(actionName) { historyManager.commitAction(actionName) }
    function pushHistorySnapshot(actionName) { historyManager.commitAction(actionName || I18n.t("lockscreen.editor.actions.modify", "Modify")) }
    function pushHistorySnapshotDebounced(actionName) { historyManager.pushSnapshotDebounced(actionName) }

    property string saveFeedbackType: "info"
    function notify(message, type) {
        if (!message) return
        saveMsg = message
        saveFeedbackType = type || "info"
        saveFeedback = true
        feedbackTimer.restart()
    }

    FileView {
        id: lockscreenConfFile
        path: root.lockscreenConfPath
        preload: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            var txt = text()
            if (txt && txt.trim() !== "") {
                var m = txt.match(/^activePreset\s*=\s*([^\r\n#]+)/m)
                if (m && m[1]) {
                    var act = m[1].trim().replace(/^['"]|['"]$/g, "")
                    if (act !== "") {
                        if (LockscreenConfig.activePreset !== act) {
                            LockscreenConfig.activePreset = act
                        }
                        if (root.initialPresetOverride === "" && (root.activePresetName !== act || !root.objects || root.objects.length === 0)) {
                            root.activePresetName = act
                            root.loadPreset(act)
                        }
                    }
                }
            }
        }
    }

    // Sistema de objetos y capas extensible (clases / tipos de widgets)
    property int schemaVersion: 1
    property real refWidth: 1920
    property real refHeight: 1080
    property var presetMeta: ({})
    property var objects: []
    readonly property var _lookupCache: ({ idMap: {}, idxMap: {} })
    property int metaRevision: 0
    readonly property bool hasNonWallpaperMasks: {
        var _mr = metaRevision
        var arr = objects || []
        for (var i = 0; i < arr.length; i++) {
            var o = arr[i]
            if (o && o.isMask === true && o.type !== "wallpaper_mask" && o.visible !== false) return true
        }
        if (selectedObjectId && isMask) {
            var selObj = getObjectById(selectedObjectId)
            if (selObj && selObj.type !== "wallpaper_mask") return true
        }
        return false
    }
    property int _selectedVisualRev: 0
    property var _pendingDirtyIds: ({})
    property var _pendingGroupAutoSelect: null
    property var _gizmosByScreen: ({})
    signal objectUpdated(var updatedIds)

    function registerGizmo(screenKey, gizmoItem) {
        var k = (screenKey && screenKey !== "") ? String(screenKey) : "@"
        _gizmosByScreen[k] = gizmoItem
    }

    function unregisterGizmo(screenKey, gizmoItem) {
        var k = (screenKey && screenKey !== "") ? String(screenKey) : "@"
        if (_gizmosByScreen[k] === gizmoItem) {
            delete _gizmosByScreen[k]
        }
    }

    function getGizmoForScreen(screenKey) {
        var k = (screenKey && screenKey !== "") ? String(screenKey) : "@"
        return _gizmosByScreen[k] || _gizmosByScreen["@"] || null
    }

    function clearPendingGroupAutoSelect() {
        _pendingGroupAutoSelect = null
    }

    ListModel {
        id: objectsModel
    }
    readonly property alias objectsListModel: objectsModel

    function _rebuildFastLookup() {
        var arr = objects || []
        var idMap = {}
        var idxMap = {}
        for (var i = 0; i < arr.length; i++) {
            var o = arr[i]
            if (o && o.id) {
                idMap[o.id] = o
                idxMap[o.id] = i
            }
        }
        _lookupCache.idMap = idMap
        _lookupCache.idxMap = idxMap
    }

    function _syncObjectsModel() {
        var arr = objects || []
        _rebuildFastLookup()

        var sameStruct = (objectsModel.count === arr.length)
        if (sameStruct) {
            for (var k = 0; k < arr.length; k++) {
                if (objectsModel.get(k).objId !== (arr[k] ? arr[k].id : "")) {
                    sameStruct = false
                    break
                }
            }
        }
        if (sameStruct) {
            for (var u = 0; u < arr.length; u++) {
                var curRev = objectsModel.get(u).rev || 1
                objectsModel.setProperty(u, "rev", curRev + 1)
            }
            metaRevision++
            return
        }

        if (arr.length === objectsModel.count + 1 && objectsModel.count > 0) {
            var prefixMatches = true
            for (var p = 0; p < objectsModel.count; p++) {
                if (objectsModel.get(p).objId !== (arr[p] ? arr[p].id : "")) {
                    prefixMatches = false
                    break
                }
            }
            if (prefixMatches) {
                var appended = arr[arr.length - 1]
                objectsModel.append({ objId: (appended && appended.id) ? String(appended.id) : "", rev: 1 })
                metaRevision++
                return
            }
        }

        objectsModel.clear()
        for (var j = 0; j < arr.length; j++) {
            var oid = (arr[j] && arr[j].id) ? String(arr[j].id) : ""
            objectsModel.append({ objId: oid, rev: 1 })
        }
        metaRevision++
    }

    function notifyObjectUpdated(idsOrId, isMetaChange, fastVisual) {
        var ids = Array.isArray(idsOrId) ? idsOrId : (idsOrId ? [idsOrId] : [])
        if (ids.length === 0) return

        var updated = []
        var touchedSel = false
        for (var i = 0; i < ids.length; i++) {
            var oid = ids[i]
            if (!oid) continue
            var idx = _lookupCache.idxMap[oid]
            if (idx === undefined || idx < 0 || idx >= objects.length || !objects[idx] || objects[idx].id !== oid) {
                _rebuildFastLookup()
                idx = _lookupCache.idxMap[oid]
            }
            if (idx === undefined || idx < 0 || idx >= objects.length || !objects[idx]) continue

            var cloned = fastVisual ? Object.assign({}, objects[idx]) : cloneObj(objects[idx])
            objects[idx] = cloned
            _lookupCache.idMap[oid] = cloned
            delete _pendingDirtyIds[oid]
            if (idx < objectsModel.count && objectsModel.get(idx).objId === oid) {
                var curRev = objectsModel.get(idx).rev || 1
                objectsModel.setProperty(idx, "rev", curRev + 1)
            }
            if (oid === selectedObjectId) touchedSel = true
            updated.push(oid)
        }
        if (updated.length > 0) {
            if (touchedSel) _selectedVisualRev++
            if (isMetaChange) metaRevision++
            objectUpdated(updated)
        }
    }

    function noteGroupAutoSelect(groupId, canvasX, canvasY, childId) {
        _pendingGroupAutoSelect = {
            groupId: groupId || "",
            canvasX: Number(canvasX) || 0,
            canvasY: Number(canvasY) || 0,
            childId: childId || "",
            ts: Date.now()
        }
    }

    function consumePendingGroupDoubleClick(groupId, canvasX, canvasY) {
        var info = _pendingGroupAutoSelect
        _pendingGroupAutoSelect = null
        if (!info || !groupId || info.groupId !== groupId) return ""
        if ((Date.now() - info.ts) > 420) return ""
        var dx = canvasX - info.canvasX
        var dy = canvasY - info.canvasY
        if ((dx * dx + dy * dy) > 64) return ""
        return info.childId || ""
    }

    onObjectsChanged: {
        _syncObjectsModel()
        LockAnimSlots.scanPreset(root.objects)
        LockEnv.scanPresetDemands(root.objects)
    }
    property string selectedObjectId: ""
    property var selectedObjectIds: []

    // Context Menu State
    property bool contextMenuVisible: false
    property real contextMenuX: 0
    property real contextMenuY: 0
    property string contextMenuTargetId: ""

    function showContextMenu(x, y, targetId) {
        contextMenuX = x
        contextMenuY = y
        contextMenuTargetId = targetId || selectedObjectId || ""
        contextMenuVisible = true
    }

    function hideContextMenu() {
        contextMenuVisible = false
    }

    // Mask Lightbox State
    property bool maskLightboxVisible: false
    property string maskLightboxUrl: ""
    property string maskLightboxTitle: ""

    function openMaskLightbox(url, title) {
        maskLightboxUrl = url || ""
        maskLightboxTitle = title || I18n.t("lockscreen.editor.lightbox.depth_mask", "Depth mask")
        maskLightboxVisible = (maskLightboxUrl !== "")
    }

    function closeMaskLightbox() {
        maskLightboxVisible = false
        maskLightboxUrl = ""
        maskLightboxTitle = ""
    }

    function isObjectSelected(id) {
        if (!id) return false
        if (selectedObjectId === id) return true
        if (selectedObjectIds && selectedObjectIds.indexOf(id) !== -1) return true
        return false
    }

    function selectObject(id, isMulti) {
        if (!isMulti && selectedObjectId === id && selectedObjectIds && selectedObjectIds.length === 1 && selectedObjectIds[0] === id) {
            requestEditorFocus()
            return
        }

        if (commitObjectsTimer.running) {
            commitObjectsNow()
        }

        if (!id) {
            selectedObjectId = ""
            selectedObjectIds = []
            syncFromSelectedObject()
            return
        }

        if (isMulti) {
            var arr = selectedObjectIds.slice()
            var idx = arr.indexOf(id)
            if (idx !== -1) {
                arr.splice(idx, 1)
                if (selectedObjectId === id) {
                    selectedObjectId = arr.length > 0 ? arr[0] : ""
                }
            } else {
                arr.push(id)
                selectedObjectId = id
            }
            selectedObjectIds = arr
        } else {
            selectedObjectId = id
            selectedObjectIds = [id]
        }
        syncFromSelectedObject()
        requestEditorFocus()
    }

    function selectMultipleObjects(ids, isAdditive) {
        if (commitObjectsTimer.running) {
            commitObjectsNow()
        }
        if (!ids || ids.length === 0) {
            if (!isAdditive) {
                selectedObjectId = ""
                selectedObjectIds = []
                syncFromSelectedObject()
            }
            return
        }

        if (isAdditive) {
            var arr = selectedObjectIds.slice()
            for (var i = 0; i < ids.length; i++) {
                if (arr.indexOf(ids[i]) === -1) {
                    arr.push(ids[i])
                }
            }
            selectedObjectIds = arr
            if (!selectedObjectId || arr.indexOf(selectedObjectId) === -1) {
                selectedObjectId = arr.length > 0 ? arr[arr.length - 1] : ""
            }
        } else {
            selectedObjectIds = ids.slice()
            selectedObjectId = ids.length > 0 ? ids[0] : ""
        }
        syncFromSelectedObject()
        requestEditorFocus()
    }

    // Objeto activo seleccionado actualmente
    readonly property var selectedObject: {
        var _r = _selectedVisualRev
        var _o = objects
        if (!selectedObjectId || selectedObjectId === "") return null
        return getObjectById(selectedObjectId)
    }

    function canAddObjectType(type) {
        if (type === "password_input" || type === "password_submit") {
            var count = 0
            for (var i = 0; i < objects.length; i++) {
                if (objects[i].type === type) count++
            }
            return count === 0
        }
        return true
    }

    readonly property var duplicateValidationErrors: {
        var dummy = objects
        return getDuplicateValidationErrors()
    }
    readonly property bool hasDuplicateObjects: duplicateValidationErrors.length > 0

    function getObjectPowerAction(obj) {
        if (!obj) return ""
        if (obj.powerAction) return obj.powerAction
        if (obj.type === "power_reboot") return "reboot"
        if (obj.type === "power_suspend") return "suspend"
        if (obj.type === "power_logout") return "logout"
        if (obj.type === "power_shutdown") return "shutdown"
        return "shutdown"
    }

    function getDuplicateValidationErrors() {
        var errors = []
        var passInputCount = 0
        var passSubmitCount = 0
        var powerActionCounts = {
            "shutdown": 0,
            "reboot": 0,
            "suspend": 0,
            "logout": 0
        }

        for (var i = 0; i < objects.length; i++) {
            var obj = objects[i]
            if (obj.type === "password_input") {
                passInputCount++
            } else if (obj.type === "password_submit") {
                passSubmitCount++
            } else if (WidgetRegistry.isPowerButton(obj.type)) {
                var act = getObjectPowerAction(obj)
                if (powerActionCounts[act] !== undefined) {
                    powerActionCounts[act]++
                } else {
                    powerActionCounts[act] = 1
                }
            }
        }

        if (passInputCount > 1) {
            errors.push(I18n.t("lockscreen.editor.presets_ui.dup_pwd_input", "Password Field (%1)").replace("%1", passInputCount))
        }
        if (passSubmitCount > 1) {
            errors.push(I18n.t("lockscreen.editor.presets_ui.dup_pwd_submit", "Submit Button (%1)").replace("%1", passSubmitCount))
        }
        if (powerActionCounts["shutdown"] > 1) {
            errors.push(I18n.t("lockscreen.editor.presets_ui.dup_shutdown", "Shut Down Button (%1)").replace("%1", powerActionCounts["shutdown"]))
        }
        if (powerActionCounts["reboot"] > 1) {
            errors.push(I18n.t("lockscreen.editor.presets_ui.dup_reboot", "Reboot Button (%1)").replace("%1", powerActionCounts["reboot"]))
        }
        if (powerActionCounts["suspend"] > 1) {
            errors.push(I18n.t("lockscreen.editor.presets_ui.dup_suspend", "Suspend Button (%1)").replace("%1", powerActionCounts["suspend"]))
        }
        if (powerActionCounts["logout"] > 1) {
            errors.push(I18n.t("lockscreen.editor.presets_ui.dup_logout", "Log Out Button (%1)").replace("%1", powerActionCounts["logout"]))
        }

        return errors
    }

    function isDuplicateObject(id) {
        var target = getObjectById(id)
        if (!target) return false

        if (target.type === "password_input") {
            var piCount = 0
            for (var i = 0; i < objects.length; i++) {
                if (objects[i].type === "password_input") piCount++
            }
            return piCount > 1
        }

        if (target.type === "password_submit") {
            var psCount = 0
            for (var j = 0; j < objects.length; j++) {
                if (objects[j].type === "password_submit") psCount++
            }
            return psCount > 1
        }

        if (WidgetRegistry.isPowerButton(target.type)) {
            var targetAct = getObjectPowerAction(target)
            var actCount = 0
            for (var k = 0; k < objects.length; k++) {
                if (WidgetRegistry.isPowerButton(objects[k].type)) {
                    if (getObjectPowerAction(objects[k]) === targetAct) actCount++
                }
            }
            return actCount > 1
        }

        return false
    }

    function getDefaultNameForType(type) {
        return ObjectFactory.getDefaultNameForType(objects, type, I18n)
    }

    function getViewportCenterRatio() {
        return ObjectFactory.getViewportCenterRatio(screenWidth, screenHeight, activeScreen, canvasZoom, canvasPanX, canvasPanY)
    }

    function createObjectByType(type, id, name, zIdx) {
        var primaryScr = (Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0] : null
        return ObjectFactory.createObjectByType({
            type: type,
            id: id,
            name: name,
            zIdx: zIdx,
            i18n: I18n,
            objects: objects,
            center: getViewportCenterRatio(),
            activeScreen: root.activeScreen,
            primaryScreen: primaryScr,
            WidgetRegistry: WidgetRegistry,
            Theme: Theme,
            LockGradientUtils: LockGradientUtils,
            fontWeights: { medium: Font.Medium, normal: Font.Normal, bold: Font.Bold }
        })
    }

    function addNewObject(type) {
        if (!canAddObjectType(type || "clock")) return null
        var newObj = createObjectByType(type || "clock")
        var center = getViewportCenterRatio()
        newObj.posX_ratio = center.x
        newObj.posY_ratio = center.y
        var newArr = objects.slice()
        newArr.push(newObj)
        objects = newArr
        selectedObjectId = newObj.id
        selectedObjectIds = [newObj.id]
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction(I18n.t("lockscreen.editor.actions.add_prefix", "Add %1").replace("%1", getDefaultNameForType(type || "clock")))
        requestEditorFocus()
        return newObj
    }

    function addNewObjectFromTemplate(tpl) {
        if (!tpl) return null
        if (tpl.isAnalogClockGroup) {
            if (!canAddObjectType("shape")) return null
            var primaryScrAclk = (Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0] : null
            var aclkBundle = ObjectFactory.createAnalogClockGroup({
                i18n: I18n,
                objects: objects,
                baseZ: objects.length + 1,
                center: getViewportCenterRatio(),
                activeScreen: root.activeScreen,
                primaryScreen: primaryScrAclk,
                WidgetRegistry: WidgetRegistry,
                Theme: Theme,
                LockGradientUtils: LockGradientUtils,
                fontWeights: { medium: Font.Medium, normal: Font.Normal, bold: Font.Bold }
            })
            var nextAclk = objects.slice()
            nextAclk.push(aclkBundle.group)
            for (var aci = 0; aci < aclkBundle.children.length; aci++) {
                nextAclk.push(aclkBundle.children[aci])
            }
            objects = nextAclk
            recalculateGroupBounds(aclkBundle.group.id)
            selectedObjectId = aclkBundle.group.id
            selectedObjectIds = [aclkBundle.group.id]
            syncFromSelectedObject()
            commitObjectsNow()
            commitAction(I18n.t("lockscreen.editor.actions.add_prefix", "Add %1").replace("%1", aclkBundle.group.name))
            requestEditorFocus()
            return aclkBundle.group
        }
        if (tpl.isCompositeClock2x2) {
            if (!canAddObjectType("clock")) return null
            var nowMs = Date.now()
            var vpCenter = getViewportCenterRatio()
            var sW = (screenWidth > 0) ? screenWidth : 1920
            var sH = (screenHeight > 0) ? screenHeight : 1080
            var grpCenterX = vpCenter.x * sW
            var grpCenterY = vpCenter.y * sH
            var grpId = "group_" + nowMs
            var baseZ = objects.length + 1
            var targetScreenVal = root.activeScreen
                ? (root.activeScreen === (Quickshell.screens && Quickshell.screens.length > 0 ? Quickshell.screens[0] : null) ? "primary" : (root.activeScreen.name || "primary"))
                : "primary"

            var digitDefs = [
                { id: "clock_" + (nowMs + 1), name: I18n.t("lockscreen.widgets.hour_digit_1", "Hour (1st Dig.)"),   timeFormat: 7,  ox: -42, oy: -56, color: "text" },
                { id: "clock_" + (nowMs + 2), name: I18n.t("lockscreen.widgets.hour_digit_2", "Hour (2nd Dig.)"),   timeFormat: 8,  ox:  42, oy: -56, color: "accent" },
                { id: "clock_" + (nowMs + 3), name: I18n.t("lockscreen.widgets.min_digit_1", "Minute (1st Dig.)"), timeFormat: 9,  ox: -42, oy:  56, color: "accent" },
                { id: "clock_" + (nowMs + 4), name: I18n.t("lockscreen.widgets.min_digit_2", "Minute (2nd Dig.)"), timeFormat: 10, ox:  42, oy:  56, color: "text" }
            ]

            var grpW = 196
            var grpH = 236
            var grpObj = {
                id: grpId,
                type: "group",
                name: tpl.name || I18n.t("lockscreen.widgets.clock_2x2", "2×2 Clock"),
                zIndex: baseZ + digitDefs.length,
                visible: true,
                locked: false,
                groupId: null,
                groupOffsetX: null,
                groupOffsetY: null,
                collapsed: false,
                childrenIds: digitDefs.map(function(d) { return d.id }),
                isMaskGroup: false,
                isMask: false,
                maskTargetId: null,
                maskTargetIds: [],
                maskCollapsed: false,
                maskMode: "cutout",
                depthCutoutMode: "normal",
                depthCutoutThreshold: 50,
                posX_ratio: Number(vpCenter.x.toFixed(4)),
                posY_ratio: Number(vpCenter.y.toFixed(4)),
                baseWidth: grpW,
                baseHeight: grpH,
                groupWidth: grpW,
                groupHeight: grpH,
                scaleX: 1.0,
                scaleY: 1.0,
                uniformScale: 1.0,
                rotation: 0.0,
                pivotX: 0.5,
                pivotY: 0.5,
                perspectiveX: 0.0,
                perspectiveY: 0.0,
                perspectiveDistance: 800.0,
                elementOpacity: 1.0,
                parallaxFollow: false,
                parallaxFactor: 1.0,
                targetScreen: targetScreenVal,
                responsiveScale: false
            }

            var nextArr = objects.slice()
            for (var di = 0; di < digitDefs.length; di++) {
                var d = digitDefs[di]
                var child = createObjectByType("clock", d.id, d.name, baseZ + di)
                child.groupId = grpId
                child.groupOffsetX = d.ox
                child.groupOffsetY = d.oy
                child.targetScreen = targetScreenVal
                child.responsiveScale = false
                child.timeFormat = d.timeFormat
                child.baseFontSize = 115
                child.baseWidth = 90
                child.baseHeight = 115
                child.textColorChoice = d.color
                child.posX_ratio = Number(((grpCenterX + d.ox) / sW).toFixed(4))
                child.posY_ratio = Number(((grpCenterY + d.oy) / sH).toFixed(4))
                nextArr.push(child)
            }
            nextArr.push(grpObj)
            objects = nextArr
            selectedObjectId = grpId
            selectedObjectIds = [grpId]
            syncFromSelectedObject()
            commitObjectsNow()
            commitAction(I18n.t("lockscreen.editor.actions.add_prefix", "Add %1").replace("%1", grpObj.name))
            requestEditorFocus()
            return grpObj
        }
        if (!canAddObjectType(tpl.type || "clock")) return null
        var newObj = createObjectByType(tpl.type || "clock")
        if (tpl.iconName !== undefined) newObj.iconName = tpl.iconName
        if (tpl.timeFormat !== undefined) newObj.timeFormat = tpl.timeFormat
        if (tpl.dateFormat !== undefined) newObj.dateFormat = tpl.dateFormat
        if (tpl.customContent !== undefined) newObj.customContent = tpl.customContent
        if (tpl.name !== undefined) newObj.name = tpl.name
        if (tpl.baseWidth !== undefined) newObj.baseWidth = tpl.baseWidth
        if (tpl.baseHeight !== undefined) newObj.baseHeight = tpl.baseHeight
        if (tpl.baseFontSize !== undefined) newObj.baseFontSize = tpl.baseFontSize
        if (tpl.fontItalic !== undefined) newObj.fontItalic = tpl.fontItalic
        if (tpl.fontWeight !== undefined) newObj.fontWeight = tpl.fontWeight
        if (tpl.letterSpacing !== undefined) newObj.letterSpacing = tpl.letterSpacing
        if (tpl.textAlign !== undefined) newObj.textAlign = tpl.textAlign
        if (tpl.shapeType !== undefined) newObj.shapeType = tpl.shapeType
        if (tpl.radiusUniform !== undefined) newObj.radiusUniform = tpl.radiusUniform
        if (tpl.radiusIndependent !== undefined) newObj.radiusIndependent = tpl.radiusIndependent
        if (tpl.radiusTopLeft !== undefined) newObj.radiusTopLeft = tpl.radiusTopLeft
        if (tpl.radiusTopRight !== undefined) newObj.radiusTopRight = tpl.radiusTopRight
        if (tpl.radiusBottomRight !== undefined) newObj.radiusBottomRight = tpl.radiusBottomRight
        if (tpl.radiusBottomLeft !== undefined) newObj.radiusBottomLeft = tpl.radiusBottomLeft
        if (tpl.fillAlpha !== undefined) newObj.fillAlpha = tpl.fillAlpha
        if (tpl.polygonSides !== undefined) newObj.polygonSides = tpl.polygonSides
        if (tpl.polygonRadius !== undefined) newObj.polygonRadius = tpl.polygonRadius
        if (tpl.circleStart !== undefined) newObj.circleStart = tpl.circleStart
        if (tpl.circleSweep !== undefined) newObj.circleSweep = tpl.circleSweep
        if (tpl.circleRatio !== undefined) newObj.circleRatio = tpl.circleRatio
        if (tpl.starPoints !== undefined) newObj.starPoints = tpl.starPoints
        if (tpl.starRatio !== undefined) newObj.starRatio = tpl.starRatio
        if (tpl.starRadius !== undefined) newObj.starRadius = tpl.starRadius
        if (tpl.glyphOffsetY !== undefined) newObj.glyphOffsetY = tpl.glyphOffsetY
        if (tpl.glyphOffsetX !== undefined) newObj.glyphOffsetX = tpl.glyphOffsetX
        if (tpl.parallaxFollow !== undefined) newObj.parallaxFollow = tpl.parallaxFollow
        if (tpl.parallaxFactor !== undefined) newObj.parallaxFactor = tpl.parallaxFactor
        if (tpl.targetScreen !== undefined) newObj.targetScreen = tpl.targetScreen
        if (tpl.focusMode !== undefined) newObj.focusMode = tpl.focusMode
        if (tpl.responsiveScale !== undefined) newObj.responsiveScale = tpl.responsiveScale
        if (tpl.pivotX !== undefined) newObj.pivotX = tpl.pivotX
        if (tpl.pivotY !== undefined) newObj.pivotY = tpl.pivotY
        if (tpl.perspectiveX !== undefined) newObj.perspectiveX = tpl.perspectiveX
        if (tpl.perspectiveY !== undefined) newObj.perspectiveY = tpl.perspectiveY
        if (tpl.perspectiveDistance !== undefined) newObj.perspectiveDistance = tpl.perspectiveDistance
        if (tpl.wrongPasswordColor !== undefined) newObj.wrongPasswordColor = tpl.wrongPasswordColor
        if (tpl.capsLockColor !== undefined) newObj.capsLockColor = tpl.capsLockColor
        if (tpl.shakeOnFail !== undefined) newObj.shakeOnFail = tpl.shakeOnFail
        if (tpl.previewState !== undefined) newObj.previewState = tpl.previewState
        if (tpl.wrongPasswordText !== undefined) newObj.wrongPasswordText = tpl.wrongPasswordText
        if (tpl.capsLockText !== undefined) newObj.capsLockText = tpl.capsLockText
        if (tpl.mediaAction !== undefined) newObj.mediaAction = tpl.mediaAction
        if (tpl.blurEnabled !== undefined) newObj.blurEnabled = tpl.blurEnabled
        if (tpl.blurAmount !== undefined) newObj.blurAmount = tpl.blurAmount
        if (tpl.blurMax !== undefined) newObj.blurMax = tpl.blurMax
        if (tpl.glassTintOpacity !== undefined) newObj.glassTintOpacity = tpl.glassTintOpacity
        if (tpl.liquidGlassEnabled !== undefined) newObj.liquidGlassEnabled = tpl.liquidGlassEnabled
        if (tpl.liquidBezel !== undefined) newObj.liquidBezel = tpl.liquidBezel
        if (tpl.liquidThickness !== undefined) newObj.liquidThickness = tpl.liquidThickness
        if (tpl.liquidIor !== undefined) newObj.liquidIor = tpl.liquidIor
        if (tpl.liquidDispersion !== undefined) newObj.liquidDispersion = tpl.liquidDispersion
        if (tpl.liquidFrost !== undefined) newObj.liquidFrost = tpl.liquidFrost
        if (tpl.liquidSaturation !== undefined) newObj.liquidSaturation = tpl.liquidSaturation
        if (tpl.liquidRim !== undefined) newObj.liquidRim = tpl.liquidRim
        if (tpl.liquidLightAngle !== undefined) newObj.liquidLightAngle = tpl.liquidLightAngle
        if (tpl.liquidTintAmount !== undefined) newObj.liquidTintAmount = tpl.liquidTintAmount
        if (tpl.hideWhenNoCover !== undefined) newObj.hideWhenNoCover = tpl.hideWhenNoCover
        if (tpl.hideWhenNoMedia !== undefined) newObj.hideWhenNoMedia = tpl.hideWhenNoMedia
        if (tpl.visibleCondition !== undefined) newObj.visibleCondition = tpl.visibleCondition
        if (tpl.templateGroupId !== undefined) newObj.templateGroupId = tpl.templateGroupId
        if (tpl.flowDirection !== undefined) newObj.flowDirection = tpl.flowDirection
        if (tpl.cardSpacing !== undefined) newObj.cardSpacing = tpl.cardSpacing
        if (tpl.maxItems !== undefined) newObj.maxItems = tpl.maxItems
        if (tpl.stackEffect !== undefined) newObj.stackEffect = tpl.stackEffect
        if (tpl.dismissMode !== undefined) newObj.dismissMode = tpl.dismissMode
        if (tpl.swipeThreshold !== undefined) newObj.swipeThreshold = tpl.swipeThreshold
        if (tpl.privacyOverride !== undefined) newObj.privacyOverride = tpl.privacyOverride
        if (tpl.notifImageRole !== undefined) newObj.notifImageRole = tpl.notifImageRole
        if (tpl.hideWhenEmpty !== undefined) newObj.hideWhenEmpty = tpl.hideWhenEmpty
        if (tpl.isNotifTemplateGroup !== undefined) newObj.isNotifTemplateGroup = tpl.isNotifTemplateGroup

        var center = getViewportCenterRatio()
        newObj.posX_ratio = center.x
        newObj.posY_ratio = center.y

        var newArr = objects.slice()
        newArr.push(newObj)
        objects = newArr
        selectedObjectId = newObj.id
        selectedObjectIds = [newObj.id]
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction(I18n.t("lockscreen.editor.actions.add_prefix", "Add %1").replace("%1", (newObj.name || I18n.t("lockscreen.widgets.unnamed_element", "Element"))))
        requestEditorFocus()
        return newObj
    }

    function createNewGroup(name) {
        var center = getViewportCenterRatio()
        var grp = {
            id: "group_" + Date.now(),
            type: "group",
            name: name || I18n.t("lockscreen.widgets.unnamed_group", "Group"),
            zIndex: objects.length + 1,
            visible: true,
            locked: false,
            groupId: null,
            collapsed: false,
            childrenIds: [],
            isMaskGroup: false,
            maskMode: "cutout",
            posX_ratio: center.x,
            posY_ratio: center.y,
            baseWidth: 360,
            baseHeight: 200,
            scaleX: 1.0,
            scaleY: 1.0,
            uniformScale: 1.0,
            rotation: 0.0,
            pivotX: 0.5,
            pivotY: 0.5,
            perspectiveX: 0.0,
            perspectiveY: 0.0,
            perspectiveDistance: 800.0,
            elementOpacity: 1.0,
            parallaxFollow: false,
            parallaxFactor: 1.0,
            responsiveScale: false
        }
        var newArr = objects.slice()
        newArr.push(grp)
        objects = newArr
        selectedObjectId = grp.id
        selectedObjectIds = [grp.id]
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction(I18n.t("lockscreen.editor.actions.create_group", "Create Group"))
        requestEditorFocus()
        return grp
    }

    function getObjectWorldCenter(obj) {
        var sW = (screenWidth > 0) ? screenWidth : 1920
        var sH = (screenHeight > 0) ? screenHeight : 1080
        return GroupAndHierarchyOps.getObjectWorldCenter(objects, obj, sW, sH, root, LockGeometry)
    }

    function recalculateGroupBounds(groupId) {
        var sW = (screenWidth > 0) ? screenWidth : 1920
        var sH = (screenHeight > 0) ? screenHeight : 1080
        var patch = GroupAndHierarchyOps.recalculateGroupBounds(objects, groupId, sW, sH, selectedObjectId, LockGeometry, root)
        if (!patch) return
        for (var k in patch) root[k] = patch[k]
    }

    function applyGroupLayout(groupId, mode, gap, align) {
        var newArr = GroupAndHierarchyOps.applyGroupLayout(objects, groupId, mode, gap, align)
        if (!newArr) return
        objects = newArr
        recalculateGroupBounds(groupId)
        syncFromSelectedObject()
        commitAction(I18n.t("lockscreen.editor.actions.group_layout", "Group Layout"))
    }

    function groupSelectedObjects() {
        var targets = (selectedObjectIds && selectedObjectIds.length > 0) ? selectedObjectIds.slice() : (selectedObjectId ? [selectedObjectId] : [])
        var sW = (screenWidth > 0) ? screenWidth : 1920
        var sH = (screenHeight > 0) ? screenHeight : 1080
        var res = GroupAndHierarchyOps.groupObjects(objects, targets, sW, sH, LockGeometry, I18n, root)
        if (!res) return
        objects = res.objects
        if (res.parentGroupId) recalculateGroupBounds(res.parentGroupId)
        selectedObjectId = res.groupId
        selectedObjectIds = [res.groupId]
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction(I18n.t("lockscreen.editor.actions.group_action", "Group"))
        requestEditorFocus()
    }

    function ungroupObject(groupId) {
        var sW = (screenWidth > 0) ? screenWidth : 1920
        var sH = (screenHeight > 0) ? screenHeight : 1080
        var res = GroupAndHierarchyOps.ungroupObject(objects, groupId, sW, sH, root, LockGeometry)
        if (!res) return
        objects = res.objects
        if (res.parentGroupId) recalculateGroupBounds(res.parentGroupId)
        if (res.releasedIds.length > 0) {
            selectedObjectId = res.releasedIds[0]
            selectedObjectIds = res.releasedIds
        } else {
            selectedObjectId = ""
            selectedObjectIds = []
        }
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction(I18n.t("lockscreen.editor.actions.ungroup_action", "Ungroup"))
    }

    function ungroupSelectedObjects() {
        var targets = (selectedObjectIds && selectedObjectIds.length > 0) ? selectedObjectIds.slice() : (selectedObjectId ? [selectedObjectId] : [])
        if (targets.length === 0) return
        var processedGroups = {}
        for (var i = 0; i < targets.length; i++) {
            var o = getObjectById(targets[i])
            if (!o) continue
            var gId = (o.type === "group") ? o.id : o.groupId
            if (gId && !processedGroups[gId]) {
                processedGroups[gId] = true
                ungroupObject(gId)
            }
        }
    }

    function copySelectedObjects() {
        var toCopy = SelectionAndClipboardOps.buildClipboardPayload(objects, selectedObjectId, selectedObjectIds, isAncestorGroup)
        if (toCopy.length === 0) return
        clipboardObjects = toCopy
        var msg = toCopy.length === 1 ? (I18n.t("lockscreen.editor.copy_paste", "Copied") + ": " + (toCopy[0].name || toCopy[0].type)) : I18n.t("lockscreen.editor.presets_ui.notify_copied_n", "%1 elements copied").replace("%1", toCopy.length)
        notify(msg, "info")
    }

    function pasteObjects() {
        var plan = SelectionAndClipboardOps.computePastePlan(clipboardObjects, objects, canAddObjectType, LockGradientUtils.isArrayLike)
        if (!plan || plan.addedCount === 0) return

        objects = plan.newObjects
        for (var i = 0; i < plan.touchedGroupIds.length; i++) {
            recalculateGroupBounds(plan.touchedGroupIds[i])
        }

        if (plan.primarySelectedId !== "") {
            selectedObjectId = plan.primarySelectedId
            selectedObjectIds = plan.newSelectedIds
            syncFromSelectedObject()
        }
        commitObjectsNow()
        commitAction(plan.addedCount === 1 ? I18n.t("lockscreen.editor.actions.paste_item", "Paste Element") : I18n.t("lockscreen.editor.actions.paste", "Paste elements") + " (" + plan.addedCount + ")")
        requestEditorFocus()
        notify(plan.addedCount === 1 ? I18n.t("lockscreen.editor.presets_ui.notify_pasted_1", "Element pasted") : I18n.t("lockscreen.editor.presets_ui.notify_pasted_n", "%1 elements pasted").replace("%1", plan.addedCount), "info")
    }

    function moveObjectToGroup(childId, targetGroupId) {
        if (!targetGroupId || targetGroupId === "none") {
            removeFromGroup(childId)
            return
        }
        removeFromGroup(childId)
        addToGroup(childId, targetGroupId)
    }

    readonly property var _objectsByIdMap: {
        var map = {}
        if (!objects) return map
        for (var i = 0; i < objects.length; i++) {
            var o = objects[i]
            if (o && o.id) map[o.id] = o
        }
        return map
    }

    readonly property var _passwordGlyphsMap: {
        var _m = metaRevision
        var map = {}
        if (!objects) return map
        for (var i = 0; i < objects.length; i++) {
            var obj = objects[i]
            if (obj && obj.groupId) {
                if (obj.isMask === true) continue
                if (!map[obj.groupId]) map[obj.groupId] = []
                map[obj.groupId].push(obj)
            }
        }
        for (var gid in map) {
            map[gid].sort(function(a, b) { return (a.zIndex || 0) - (b.zIndex || 0) })
        }
        return map
    }

    function getObjectById(id) {
        if (!id) return null
        var idx = _lookupCache.idxMap[id]
        if (idx !== undefined && objects && idx < objects.length && objects[idx] && objects[idx].id === id) {
            return objects[idx]
        }
        return _objectsByIdMap[id] ?? _lookupCache.idMap[id] ?? null
    }

    function isAncestorGroup(ancestorId, objId) {
        if (!ancestorId || !objId) return false
        var cur = getObjectById(objId)
        var guard = 0
        while (cur && cur.groupId && guard++ < 64) {
            if (cur.groupId === ancestorId) return true
            cur = getObjectById(cur.groupId)
        }
        return false
    }

    function getAvailableMaskTargets(maskObjId) {
        return MaskAndDepthOps.getAvailableMaskTargets(objects, maskObjId, isAncestorGroup)
    }

    function getAvailableMasks() {
        return MaskAndDepthOps.getAvailableMasks(objects)
    }

    function maskSelectedWithTop() {
        var selIds = (selectedObjectIds && selectedObjectIds.length > 0) ? selectedObjectIds.slice() : (selectedObjectId ? [selectedObjectId] : [])
        if (selIds.length < 2) return
        var selObjs = []
        for (var i = 0; i < selIds.length; i++) {
            var o = getObjectById(selIds[i])
            if (o) selObjs.push(o)
        }
        if (selObjs.length < 2) return
        selObjs.sort(function(a, b) {
            var za = (a.zIndex !== undefined && a.zIndex !== null) ? a.zIndex : 0
            var zb = (b.zIndex !== undefined && b.zIndex !== null) ? b.zIndex : 0
            return zb - za
        })
        var maskObj = selObjs[0]
        var targetIds = []
        for (var j = 1; j < selObjs.length; j++) {
            targetIds.push(selObjs[j].id)
        }
        setObjectMask(maskObj.id, true)
        setMaskMode(maskObj.id, "clipping")
        for (var k = 0; k < targetIds.length; k++) {
            addMaskTarget(maskObj.id, targetIds[k])
        }
        commitAction(I18n.t("lockscreen.editor.actions.make_clip_mask", "Make Clipping Mask"))
    }

    function reorderLayer(draggedId, targetId, insertAbove) {
        if (!draggedId || !targetId || draggedId === targetId) return
        var newArr = objects.slice()
        var fromIdx = -1
        var toIdx = -1
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === draggedId) fromIdx = i
            if (newArr[i].id === targetId) toIdx = i
        }
        if (fromIdx === -1 || toIdx === -1) return

        // Si se mueve un grupo, mover el grupo y todos sus descendientes juntos como bloque
        var movingIds = [draggedId]
        for (var c = 0; c < newArr.length; c++) {
            if (newArr[c].id !== draggedId && isAncestorGroup(draggedId, newArr[c].id)) {
                movingIds.push(newArr[c].id)
            }
        }

        var movingItems = []
        var remainingArr = []
        for (var a = 0; a < newArr.length; a++) {
            if (movingIds.indexOf(newArr[a].id) !== -1) {
                movingItems.push(newArr[a])
            } else {
                remainingArr.push(newArr[a])
            }
        }

        var targetNewIdx = -1
        for (var b = 0; b < remainingArr.length; b++) {
            if (remainingArr[b].id === targetId) { targetNewIdx = b; break }
        }
        if (targetNewIdx === -1) return

        var insertIdx = insertAbove ? targetNewIdx + 1 : targetNewIdx
        if (insertIdx < 0) insertIdx = 0
        if (insertIdx > remainingArr.length) insertIdx = remainingArr.length

        for (var m = 0; m < movingItems.length; m++) {
            remainingArr.splice(insertIdx + m, 0, movingItems[m])
        }

        for (var j = 0; j < remainingArr.length; j++) {
            remainingArr[j] = Object.assign({}, remainingArr[j])
            remainingArr[j].zIndex = j + 1
        }
        objects = remainingArr
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction(I18n.t("lockscreen.editor.actions.reorder_layer", "Reorder layer"))
        requestEditorFocus()
    }

    function setObjectMask(objId, enabled) {
        var next = MaskAndDepthOps.computeObjectMask(objects, objId, enabled, isAncestorGroup, getObjectById)
        if (!next) return
        objects = next
        syncFromSelectedObject()
    }

    function makeClippingMask(objId) {
        var next = MaskAndDepthOps.computeClippingMask(objects, selectedObjectIds, objId || selectedObjectId, getObjectById)
        if (!next) return
        objects = next
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction(I18n.t("lockscreen.editor.actions.make_clip_mask", "Make Clipping Mask"))
    }

    function releaseClippingMask(objId) {
        var next = MaskAndDepthOps.computeReleaseClippingMask(objects, objId || selectedObjectId)
        if (!next) return
        objects = next
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction(I18n.t("lockscreen.editor.actions.release_clip_mask", "Release Clipping Mask"))
    }

    function setMaskMode(objId, mode) {
        var id = objId || selectedObjectId
        var next = MaskAndDepthOps.computeMaskMode(objects, id, mode)
        if (!next) return
        objects = next
        if (selectedObjectId === id) {
            maskMode = mode
        }
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction(mode === "clipping" ? I18n.t("lockscreen.editor.actions.mode_clip_mask", "Clipping Mask Mode") : I18n.t("lockscreen.editor.actions.mode_depth_cutout", "Depth Cutout Mode"))
    }

    function setMaskTarget(objId, targetId) {
        var next = MaskAndDepthOps.computeSetMaskTarget(objects, objId, targetId, getObjectById)
        if (!next) return
        objects = next
        syncFromSelectedObject()
    }

    function addMaskTarget(maskId, targetId) {
        var next = MaskAndDepthOps.computeAddMaskTarget(objects, maskId, targetId, getObjectById)
        if (!next) return
        objects = next
        syncFromSelectedObject()
    }

    function removeMaskTarget(maskId, targetId) {
        var next = MaskAndDepthOps.computeRemoveMaskTarget(objects, maskId, targetId)
        if (!next) return
        objects = next
        syncFromSelectedObject()
    }

    function toggleMaskTarget(maskId, targetId) {
        var obj = getObjectById(maskId)
        if (!obj) return
        var targets = obj.maskTargetIds || (obj.maskTargetId ? [obj.maskTargetId] : [])
        if (targets.indexOf(targetId) !== -1) {
            removeMaskTarget(maskId, targetId)
        } else {
            addMaskTarget(maskId, targetId)
        }
    }

    function isMaskTarget(maskId, targetId) {
        var obj = getObjectById(maskId)
        if (!obj) return false
        var targets = obj.maskTargetIds || (obj.maskTargetId ? [obj.maskTargetId] : [])
        return targets.indexOf(targetId) !== -1
    }

    function toggleMaskCollapse(maskId) {
        var obj = getObjectById(maskId)
        if (!obj) return
        obj.maskCollapsed = !obj.maskCollapsed
        notifyObjectUpdated([maskId], true, true)
        syncFromSelectedObject()
    }

    function getMaskTargets(maskId) {
        var obj = getObjectById(maskId)
        if (!obj) return []
        var targets = obj.maskTargetIds || (obj.maskTargetId ? [obj.maskTargetId] : [])
        var res = []
        for (var i = 0; i < targets.length; i++) {
            var tObj = getObjectById(targets[i])
            if (tObj) res.push(tObj)
        }
        return res
    }

    function toggleMaskBelow(objId) {
        var obj = getObjectById(objId)
        if (!obj) return
        setObjectMask(objId, !obj.isMask)
    }

    function setWallpaperMaskModel(objId, modelName) {
        var obj = getObjectById(objId)
        if (obj) {
            obj.maskModelName = modelName
            notifyObjectUpdated([objId], true, false)
        }
        if (selectedObjectId === objId) {
            maskModelName = modelName
        }

        // Asociar este modelo para los wallpapers de todas las pantallas activas
        if (typeof WallpaperMaskService !== "undefined" && typeof Quickshell !== "undefined" && Quickshell.screens) {
            for (var s = 0; s < Quickshell.screens.length; s++) {
                var scr = Quickshell.screens[s]
                if (scr && scr.name) {
                    var wp = getWallpaperForScreen(scr.name)
                    if (wp && !WallpaperConfig.isVideoFile(wp)) WallpaperMaskService.setWallpaperModel(wp, modelName)
                }
            }
        }

        pushHistorySnapshotDebounced(I18n.t("lockscreen.editor.actions.mask_model", "Mask Model"))
    }

    function setWallpaperMaskModelForScreen(objId, modelName, screenName) {
        var scName = screenName || (activeScreen ? activeScreen.name : "")
        var wpPath = getWallpaperForScreen(scName)

        var obj = getObjectById(objId)
        if (obj) {
            obj.maskModelName = modelName
            obj.screenModels = {}
            obj.wallpaperModels = {}
            notifyObjectUpdated([objId], true, false)
        }

        if (wpPath && !WallpaperConfig.isVideoFile(wpPath) && typeof WallpaperMaskService !== "undefined") {
            WallpaperMaskService.setWallpaperModel(wpPath, modelName)
            var inv = (selectedObjectId === objId) ? invertMask : false
            var cVal = (selectedObjectId === objId && maskChoke !== undefined) ? maskChoke : 1.5
            WallpaperMaskService.requestGeneration(wpPath, modelName, inv, true, cVal, scName)
        }

        pushHistorySnapshotDebounced(I18n.t("lockscreen.editor.actions.mask_model_screen", "Mask Model (%1)").replace("%1", (scName || I18n.t("lockscreen.editor.hud.screen", "Screen"))))
    }

    function setWallpaperMaskInverted(objId, inverted) {
        var obj = getObjectById(objId)
        if (obj) {
            obj.invertMask = inverted
            notifyObjectUpdated([objId], true, false)
        }
        if (selectedObjectId === objId) {
            invertMask = inverted
        }
        pushHistorySnapshotDebounced(I18n.t("lockscreen.editor.actions.invert_mask", "Invert Mask"))
    }

    function setWallpaperMaskChoke(objId, chokeVal) {
        var obj = getObjectById(objId)
        if (obj) {
            obj.maskChoke = chokeVal
            notifyObjectUpdated([objId], true, false)
        }
        if (selectedObjectId === objId) {
            maskChoke = chokeVal
        }
        pushHistorySnapshotDebounced(I18n.t("lockscreen.editor.actions.choke_mask", "Mask Choke"))
    }

    function setDepthCutoutMode(objId, mode) {
        var obj = getObjectById(objId)
        if (obj) {
            obj.depthCutoutMode = mode
            notifyObjectUpdated([objId], true, false)
        }
        if (selectedObjectId === objId) depthCutoutMode = mode
        pushHistorySnapshotDebounced(I18n.t("lockscreen.editor.actions.depth_cutout_mode", "Depth Cutout Mode"))
    }

    function setDepthCutoutThreshold(objId, threshold) {
        var val = Math.max(1, Math.min(100, Math.round(threshold)))
        var obj = getObjectById(objId)
        if (obj) {
            obj.depthCutoutThreshold = val
            notifyObjectUpdated([objId], false, true)
        }
        if (selectedObjectId === objId) depthCutoutThreshold = val
        pushHistorySnapshotDebounced(I18n.t("lockscreen.editor.actions.depth_cutout_threshold", "Adjust Depth Threshold"))
    }

    readonly property bool isSelectedObjectWallpaperMaskTarget: MaskAndDepthOps.isWallpaperMaskTarget(objects, selectedObjectId, getObjectById)

    function getWallpaperMaskForObject(objId) {
        return MaskAndDepthOps.getWallpaperMaskForObject(objects, objId, activeScreen ? activeScreen.name : "", getObjectById)
    }

    property string activeWallpaperPath: ""

    function getWallpaperForScreen(screenOrName) {
        var sName = ""
        if (typeof screenOrName === "string") {
            if (screenOrName === "primary") {
                sName = (Quickshell.screens && Quickshell.screens.length > 0) ? (Quickshell.screens[0].name || "") : ""
            } else if (screenOrName !== "all") {
                sName = screenOrName
            }
        } else if (screenOrName && screenOrName.name) {
            sName = screenOrName.name
        }

        if (sName === "" && root.activeScreen && root.activeScreen.name) {
            sName = root.activeScreen.name
        }

        if (sName !== "") {
            if (typeof WallpaperConfig !== "undefined") {
                var wp = WallpaperConfig.getWallpaperForMonitor(sName)
                if (wp && wp !== "") return wp
            }
        }
        if (root.activeWallpaperPath && root.activeWallpaperPath !== "") {
            return root.activeWallpaperPath
        }
        return ""
    }

    function getWallpaperForActiveScreen() {
        return getWallpaperForScreen(root.activeScreen)
    }

    function getMaskForScreen(screenOrName) {
        var sName = ""
        if (typeof screenOrName === "string") {
            if (screenOrName === "primary") {
                sName = (Quickshell.screens && Quickshell.screens.length > 0) ? (Quickshell.screens[0].name || "") : ""
            } else if (screenOrName !== "all") {
                sName = screenOrName
            }
        } else if (screenOrName && screenOrName.name) {
            sName = screenOrName.name
        }

        if (sName === "" && root.activeScreen && root.activeScreen.name) {
            sName = root.activeScreen.name
        }

        if (sName !== "") {
            if (typeof WallpaperConfig !== "undefined") {
                var m = WallpaperConfig.getMaskForMonitor(sName)
                if (m && m !== "") return m
            }
        }
        return ""
    }

    function getMaskForActiveScreen() {
        return getMaskForScreen(root.activeScreen)
    }

    function regenerateWallpaperMask(objId) {
        var obj = getObjectById(objId)
        if (!obj) return
        var mName = obj.maskModelName || (typeof WallpaperMaskService !== "undefined" ? WallpaperMaskService.defaultModel : "birefnet-general")
        var inv = obj.invertMask ?? false
        var chokeVal = (obj.maskChoke !== undefined && obj.maskChoke !== null) ? obj.maskChoke : 1.5
        if (typeof WallpaperMaskService === "undefined") return

        // Generar secuencialmente para cada monitor con wallpaper distinto (pantalla 1 primero, pantalla 2 después)
        var generated = {}
        if (typeof Quickshell !== "undefined" && Quickshell.screens) {
            for (var i = 0; i < Quickshell.screens.length; i++) {
                var scr = Quickshell.screens[i]
                if (!scr || !scr.name) continue
                var wp = root.getWallpaperForScreen(scr.name)
                if (wp && wp !== "" && !WallpaperConfig.isVideoFile(wp) && !generated[wp]) {
                    generated[wp] = true
                    var effM = WallpaperMaskService.getEffectiveModelForWallpaper(wp, mName)
                    WallpaperMaskService.requestGeneration(wp, effM, inv, true, chokeVal, scr.name)
                }
            }
        }
        // Fallback: si no se generó nada, usar pantalla activa
        var anyGenerated = false
        for (var k in generated) { anyGenerated = true; break }
        if (!anyGenerated) {
            var fallbackWp = root.getWallpaperForScreen(root.activeScreen)
            if (fallbackWp && !WallpaperConfig.isVideoFile(fallbackWp)) {
                var actName = (root.activeScreen && root.activeScreen.name) ? root.activeScreen.name : ""
                var effFallback = WallpaperMaskService.getEffectiveModelForWallpaper(fallbackWp, mName)
                WallpaperMaskService.requestGeneration(fallbackWp, effFallback, inv, true, chokeVal, actName)
            }
        }
    }

    function hasWallpaperMask() {
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].type === "wallpaper_mask") {
                return true
            }
        }
        return false
    }

    function addWallpaperMask() {
        var actName = root.activeScreen ? root.activeScreen.name : ""
        var wmCount = 0
        for (var c = 0; c < objects.length; c++) {
            if (objects[c] && objects[c].type === "wallpaper_mask") wmCount++
        }
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].type === "wallpaper_mask") {
                var obj = objects[i]
                if (!actName || obj.targetScreen === actName || (obj.targetScreen === "all" && wmCount === 1)) {
                    if (obj.visible === false) {
                        var nextArr = objects.slice()
                        var upd = cloneObj(obj)
                        upd.visible = true
                        nextArr[i] = upd
                        objects = nextArr
                        notifyObjectUpdated([upd.id], true, true)
                    }
                    selectedObjectId = obj.id
                    selectedObjectIds = [obj.id]
                    syncFromSelectedObject()
                    return
                }
            }
        }
        var newObj = addNewObject("wallpaper_mask")
        if (newObj && actName) {
            setObjectTargetScreen(newObj.id, actName)
        }
    }

    function getAvailableGroups(excludeId) {
        var grps = []
        var excluded = {}
        if (excludeId) {
            excluded[excludeId] = true
            var changed = true
            while (changed) {
                changed = false
                for (var k = 0; k < objects.length; k++) {
                    if (objects[k].groupId && excluded[objects[k].groupId] && !excluded[objects[k].id]) {
                        excluded[objects[k].id] = true
                        changed = true
                    }
                }
            }
        }
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].type === "group" && !excluded[objects[i].id]) {
                grps.push(objects[i])
            }
        }
        return grps
    }

    function addToGroup(childId, groupId) {
        var sW = (screenWidth > 0) ? screenWidth : 1920
        var sH = (screenHeight > 0) ? screenHeight : 1080
        var grp = getObjectById(groupId)
        if (!grp || childId === groupId) return

        // Cycle check: verify groupId is not childId and not a descendant of childId
        var checkG = grp
        var guardCheck = 0
        while (checkG && guardCheck++ < 64) {
            if (checkG.id === childId) return
            checkG = checkG.groupId ? getObjectById(checkG.groupId) : null
        }

        var isPwdGroup = grp.isPasswordShapesGroup
        if (!isPwdGroup && grp.groupId) {
            var p = getObjectById(grp.groupId)
            var guardP = 0
            while (p && guardP++ < 64) {
                if (p.isPasswordShapesGroup) {
                    isPwdGroup = true
                    break
                }
                p = p.groupId ? getObjectById(p.groupId) : null
            }
        }
        var child = getObjectById(childId)
        if (isPwdGroup && child && !canAddToPasswordShapesGroup(child.type)) {
            saveFeedback = true
            saveMsg = I18n.t("lockscreen.editor.presets_ui.notify_pwd_shapes_only", "Only shapes or subgroups are allowed inside Password Shapes")
            feedbackTimer.restart()
            return
        }

        var grpPos = getObjectWorldCenter(grp)
        var childPos = getObjectWorldCenter(child)
        var dx = childPos.x - grpPos.x
        var dy = childPos.y - grpPos.y
        var invRad = -grpPos.rot * (Math.PI / 180.0)
        var unrotX = Math.round((dx * Math.cos(invRad) - dy * Math.sin(invRad)) / Math.max(0.001, grpPos.scaleX))
        var unrotY = Math.round((dx * Math.sin(invRad) + dy * Math.cos(invRad)) / Math.max(0.001, grpPos.scaleY))

        var newArr = objects.slice()
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === childId) {
                newArr[i] = Object.assign({}, newArr[i])
                newArr[i].groupId = groupId
                newArr[i].targetScreen = grp.targetScreen
                newArr[i].groupOffsetX = unrotX
                newArr[i].groupOffsetY = unrotY
            }
            if (newArr[i].id === groupId) {
                newArr[i] = Object.assign({}, newArr[i])
                if (!newArr[i].childrenIds) newArr[i].childrenIds = []
                if (newArr[i].childrenIds.indexOf(childId) === -1) {
                    newArr[i].childrenIds.push(childId)
                }
            }
        }
        objects = newArr
        recalculateGroupBounds(groupId)
        commitObjectsNow()
    }

    /**
     * Determina si un tipo de elemento puede agregarse al grupo de formas de contraseña.
     * @param {string} type - Tipo de objeto ('shape', 'group', etc.).
     * @returns {bool} True si es una figura simple o un subgrupo compuesto.
     */
    function canAddToPasswordShapesGroup(type) {
        return type === "shape" || type === "group"
    }

    /**
     * Asegura la existencia y vinculación del grupo especial 'Formas de Contraseña'.
     * Si ya existe un grupo especial, lo vincula al passwordInput; si no existe, lo crea.
     * @param {string} passwordInputId - ID del widget EditablePasswordInput.
     * @returns {string} ID del grupo especial de formas de contraseña.
     */
    function ensurePasswordShapesGroup(passwordInputId) {
        var pwdObj = getObjectById(passwordInputId)
        if (pwdObj && pwdObj.glyphGroupId) {
            var existing = getObjectById(pwdObj.glyphGroupId)
            if (existing && existing.type === "group" && existing.isPasswordShapesGroup) {
                if (!pwdObj.useCustomShapes) {
                    var nArr = objects.slice()
                    for (var k = 0; k < nArr.length; k++) {
                        if (nArr[k].id === pwdObj.id) {
                            nArr[k] = Object.assign({}, nArr[k])
                            nArr[k].useCustomShapes = true
                            break
                        }
                    }
                    objects = nArr
                    commitObjectsNow()
                    if (selectedObjectId === pwdObj.id) {
                        syncFromSelectedObject()
                    }
                }
                return existing.id
            }
        }

        for (var i = 0; i < objects.length; i++) {
            if (objects[i].type === "group" && objects[i].isPasswordShapesGroup) {
                if (pwdObj) {
                    var nArr2 = objects.slice()
                    for (var k2 = 0; k2 < nArr2.length; k2++) {
                        if (nArr2[k2].id === pwdObj.id) {
                            nArr2[k2] = Object.assign({}, nArr2[k2])
                            nArr2[k2].useCustomShapes = true
                            nArr2[k2].glyphGroupId = objects[i].id
                            break
                        }
                    }
                    objects = nArr2
                    commitObjectsNow()
                    if (selectedObjectId === pwdObj.id) {
                        syncFromSelectedObject()
                    }
                }
                return objects[i].id
            }
        }

        return createSpecialPasswordShapesGroup(pwdObj)
    }

    /**
     * Crea desde cero el grupo especial 'Formas de Contraseña' con elementos predefinidos
     * (Cuadrado, Círculo y Cruz Compuesta) posicionados por fuera del espacio de pantalla.
     * @param {object|null} pwdObj - Objeto password_input al que vincular el grupo.
     * @returns {string} ID del grupo especial creado.
     */
    function createSpecialPasswordShapesGroup(pwdObj) {
        var sW = (screenWidth > 0) ? screenWidth : 1920
        var sH = (screenHeight > 0) ? screenHeight : 1080

        var shapesGroupId = "group_pwd_shapes_" + Date.now()
        var specialGroup = createObjectByType("group", shapesGroupId, I18n.t("lockscreen.widgets.pwd_shapes_group", "Password Shapes"))
        specialGroup.isPasswordShapesGroup = true
        specialGroup.passwordInputId = pwdObj ? pwdObj.id : ""

        // Posicionar fuera del espacio de pantalla por defecto (abajo del marco visible)
        specialGroup.posX_ratio = pwdObj ? pwdObj.posX_ratio : 0.5
        specialGroup.posY_ratio = 1.15

        var groupAbsX = specialGroup.posX_ratio * sW
        var groupAbsY = specialGroup.posY_ratio * sH

        var shape1Id = "pwd_shape_rect_" + Date.now()
        var shape1 = createObjectByType("shape", shape1Id, I18n.t("lockscreen.widgets.pwd_shape_square", "Square"), specialGroup.zIndex + 1)
        shape1.textColorChoice = "color15"
        shape1.shapeType = "rectangle"
        shape1.radiusUniform = 4.0
        shape1.groupId = shapesGroupId
        shape1.groupOffsetX = -80
        shape1.groupOffsetY = 0
        shape1.baseWidth = 32
        shape1.baseHeight = 32
        shape1.posX_ratio = Number(((groupAbsX - 80) / sW).toFixed(4))
        shape1.posY_ratio = Number((groupAbsY / sH).toFixed(4))

        var shape2Id = "pwd_shape_circle_" + (Date.now() + 1)
        var shape2 = createObjectByType("shape", shape2Id, I18n.t("lockscreen.widgets.pwd_shape_circle", "Circle"), specialGroup.zIndex + 2)
        shape2.textColorChoice = "color15"
        shape2.shapeType = "circle"
        shape2.groupId = shapesGroupId
        shape2.groupOffsetX = -20
        shape2.groupOffsetY = 0
        shape2.baseWidth = 32
        shape2.baseHeight = 32
        shape2.posX_ratio = Number(((groupAbsX - 20) / sW).toFixed(4))
        shape2.posY_ratio = Number((groupAbsY / sH).toFixed(4))

        var subGroupId = "pwd_subgroup_cross_" + (Date.now() + 2)
        var subGroup = createObjectByType("group", subGroupId, I18n.t("lockscreen.widgets.pwd_shape_cross", "Composite Cross"), specialGroup.zIndex + 3)
        subGroup.groupId = shapesGroupId
        subGroup.groupOffsetX = 50
        subGroup.groupOffsetY = 0
        subGroup.baseWidth = 32
        subGroup.baseHeight = 32
        var subGroupAbsX = groupAbsX + 50
        var subGroupAbsY = groupAbsY + 0
        subGroup.posX_ratio = Number((subGroupAbsX / sW).toFixed(4))
        subGroup.posY_ratio = Number((subGroupAbsY / sH).toFixed(4))

        var subChild1Id = "pwd_sub_cross_h_" + (Date.now() + 3)
        var subChild1 = createObjectByType("shape", subChild1Id, I18n.t("lockscreen.widgets.pwd_shape_hbar", "Horizontal Bar"), subGroup.zIndex + 1)
        subChild1.textColorChoice = "color15"
        subChild1.shapeType = "rectangle"
        subChild1.radiusUniform = 2.0
        subChild1.groupId = subGroupId
        subChild1.groupOffsetX = 0
        subChild1.groupOffsetY = 0
        subChild1.baseWidth = 28
        subChild1.baseHeight = 8
        subChild1.posX_ratio = subGroup.posX_ratio
        subChild1.posY_ratio = subGroup.posY_ratio

        var subChild2Id = "pwd_sub_cross_v_" + (Date.now() + 4)
        var subChild2 = createObjectByType("shape", subChild2Id, I18n.t("lockscreen.widgets.pwd_shape_vbar", "Vertical Bar"), subGroup.zIndex + 2)
        subChild2.textColorChoice = "color15"
        subChild2.shapeType = "rectangle"
        subChild2.radiusUniform = 2.0
        subChild2.groupId = subGroupId
        subChild2.groupOffsetX = 0
        subChild2.groupOffsetY = 0
        subChild2.baseWidth = 8
        subChild2.baseHeight = 28
        subChild2.posX_ratio = subGroup.posX_ratio
        subChild2.posY_ratio = subGroup.posY_ratio

        subGroup.childrenIds = [subChild1Id, subChild2Id]
        specialGroup.childrenIds = [shape1Id, shape2Id, subGroupId]

        var newArr = objects.slice()
        newArr.push(specialGroup)
        newArr.push(shape1)
        newArr.push(shape2)
        newArr.push(subGroup)
        newArr.push(subChild1)
        newArr.push(subChild2)

        if (pwdObj) {
            for (var p = 0; p < newArr.length; p++) {
                if (newArr[p].id === pwdObj.id) {
                    newArr[p] = Object.assign({}, newArr[p])
                    newArr[p].useCustomShapes = true
                    newArr[p].glyphGroupId = shapesGroupId
                    break
                }
            }
        }

        objects = newArr
        recalculateGroupBounds(subGroupId)
        recalculateGroupBounds(shapesGroupId)
        commitObjectsNow()
        if (selectedObjectId === (pwdObj ? pwdObj.id : "")) {
            syncFromSelectedObject()
        }
        commitAction(I18n.t("lockscreen.editor.actions.create_pwd_shapes", "Create Password Shapes"))
        return shapesGroupId
    }

    /**
     * Resuelve y ordena determinísticamente las formas y subgrupos hijos directos
     * que pertenecen al grupo de glifos de contraseña.
     * @param {string} glyphGroupId - ID del grupo contenedor de formas de contraseña.
     * @returns {Array} Lista de objetos hijos ordenados por zIndex ascendente.
     */
    readonly property var _emptyArray: []

    function resolvePasswordGlyphs(glyphGroupId) {
        if (!glyphGroupId) return _emptyArray
        return _passwordGlyphsMap[glyphGroupId] || _emptyArray
    }

    /**
     * Obtiene el glifo que corresponde a una posición específica de contraseña
     * según el modo de distribución ('cycle' o 'random').
     * @param {string} glyphGroupId - ID del grupo de formas de contraseña.
     * @param {int} index - Posición del carácter tecleado (0-indexed).
     * @param {string} distribution - Modo de distribución ('cycle' o 'random').
     * @returns {object|null} Objeto forma o subgrupo que representa el glifo.
     */
    function getGlyphForIndex(glyphGroupId, index, distribution) {
        var glyphs = resolvePasswordGlyphs(glyphGroupId)
        if (!glyphs || glyphs.length === 0) return null
        if (distribution === "random") {
            var idx = Math.floor(Math.abs(Math.sin(index + 1) * 10000)) % glyphs.length
            return glyphs[idx]
        }
        return glyphs[index % glyphs.length]
    }

    /**
     * Activa o desactiva el uso de formas personalizadas en el widget de contraseña.
     * @param {string} passwordInputId - ID del widget password_input.
     * @param {bool} enable - True para activar y vincular el grupo; False para desactivar.
     */
    function togglePasswordCustomShapes(passwordInputId, enable) {
        if (!passwordInputId) return
        if (enable) {
            ensurePasswordShapesGroup(passwordInputId)
        } else {
            var newArr = objects.slice()
            for (var i = 0; i < newArr.length; i++) {
                if (newArr[i].id === passwordInputId) {
                    newArr[i] = Object.assign({}, newArr[i])
                    newArr[i].useCustomShapes = false
                    break
                }
            }
            objects = newArr
            commitObjectsNow()
            if (selectedObjectId === passwordInputId) {
                syncFromSelectedObject()
            }
        }
        commitAction(I18n.t("lockscreen.editor.actions.pwd_shapes", "Password Shapes"))
    }

    /**
     * Crea un grupo plantilla editable de tarjeta de notificación y lo vincula al widget notif_list seleccionado.
     */
    function createNotifTemplateGroupForSelectedList() {
        var listObj = (selectedObject && selectedObject.type === "notif_list") ? selectedObject : null
        var primaryScr = (Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0] : null
        var refCenter = listObj
            ? { x: Number(listObj.posX_ratio ?? 0.5), y: Number(listObj.posY_ratio ?? 0.5) }
            : getViewportCenterRatio()

        var bundle = ObjectFactory.createNotifTemplateGroupObjects({
            i18n: I18n,
            objects: objects,
            baseZ: objects.length + 1,
            center: refCenter,
            activeScreen: root.activeScreen,
            primaryScreen: primaryScr,
            WidgetRegistry: WidgetRegistry,
            Theme: Theme,
            LockGradientUtils: LockGradientUtils,
            fontWeights: { medium: Font.Medium, normal: Font.Normal, bold: Font.Bold }
        })

        var newArr = objects.slice()
        newArr.push(bundle.group)
        for (var i = 0; i < bundle.children.length; i++) {
            newArr.push(bundle.children[i])
        }
        if (listObj) {
            for (var j = 0; j < newArr.length; j++) {
                if (newArr[j].id === listObj.id) {
                    newArr[j] = Object.assign({}, newArr[j], { templateGroupId: bundle.group.id })
                    break
                }
            }
        }

        objects = newArr
        recalculateGroupBounds(bundle.group.id)
        commitObjectsNow()
        if (listObj && selectedObjectId === listObj.id) {
            syncFromSelectedObject()
        } else {
            selectedObjectId = bundle.group.id
            selectedObjectIds = [bundle.group.id]
            syncFromSelectedObject()
        }
        commitAction(I18n.t("lockscreen.editor.notif.create_tpl_act", "Create Notification Template"))
        return bundle.group.id
    }

    function removeFromGroup(childId) {
        var sW = (screenWidth > 0) ? screenWidth : 1920
        var sH = (screenHeight > 0) ? screenHeight : 1080
        var newArr = objects.slice()
        var oldGrpId = null
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === childId) {
                newArr[i] = Object.assign({}, newArr[i])
                oldGrpId = newArr[i].groupId
                if (oldGrpId) {
                    var grp = getObjectById(oldGrpId)
                    var worldPos = getObjectWorldCenter(newArr[i])
                    if (grp && grp.groupId) {
                        var parentGrp = getObjectById(grp.groupId)
                        newArr[i].groupId = parentGrp ? parentGrp.id : null
                        if (parentGrp) {
                            var pPos = getObjectWorldCenter(parentGrp)
                            var dx = worldPos.x - pPos.x
                            var dy = worldPos.y - pPos.y
                            var invPRad = -pPos.rot * (Math.PI / 180.0)
                            newArr[i].groupOffsetX = Math.round((dx * Math.cos(invPRad) - dy * Math.sin(invPRad)) / Math.max(0.001, pPos.scaleX))
                            newArr[i].groupOffsetY = Math.round((dx * Math.sin(invPRad) + dy * Math.cos(invPRad)) / Math.max(0.001, pPos.scaleY))
                        } else {
                            newArr[i].posX_ratio = Number((worldPos.x / sW).toFixed(4))
                            newArr[i].posY_ratio = Number((worldPos.y / sH).toFixed(4))
                            newArr[i].groupOffsetX = null
                            newArr[i].groupOffsetY = null
                        }
                    } else {
                        newArr[i].posX_ratio = Number((worldPos.x / sW).toFixed(4))
                        newArr[i].posY_ratio = Number((worldPos.y / sH).toFixed(4))
                        newArr[i].groupId = null
                        newArr[i].groupOffsetX = null
                        newArr[i].groupOffsetY = null
                        if (newArr[i].positionMode === "anchor") {
                            var rAx = (newArr[i].anchorX !== undefined && newArr[i].anchorX !== null) ? Number(newArr[i].anchorX) : 0.5
                            var rAy = (newArr[i].anchorY !== undefined && newArr[i].anchorY !== null) ? Number(newArr[i].anchorY) : 0.5
                            var rMonScale = Math.max(0.01, LockGeometry.getEffectiveMonitorScale(newArr[i], null, sW, sH, root))
                            var rOff = LockGeometry.computeAnchorOffsetsFromPos(worldPos.x, worldPos.y, rAx, rAy, sW, sH, rMonScale)
                            newArr[i].anchorOffsetX = rOff.x
                            newArr[i].anchorOffsetY = rOff.y
                        }
                    }
                }
            }
        }
        if (oldGrpId) {
            for (var j = 0; j < newArr.length; j++) {
                if (newArr[j].id === oldGrpId && newArr[j].childrenIds) {
                    newArr[j] = Object.assign({}, newArr[j])
                    newArr[j].childrenIds = newArr[j].childrenIds.filter(function(id) { return id !== childId })
                }
            }
        }
        objects = newArr
        if (oldGrpId) recalculateGroupBounds(oldGrpId)
        commitObjectsNow()
    }

    function extractLayer(objId, fromGroupId, fromMaskId) {
        if (!objId) return
        if (fromGroupId) {
            removeFromGroup(objId)
        }
        if (fromMaskId) {
            removeMaskTarget(fromMaskId, objId)
        }
        commitObjectsNow()
        commitAction(I18n.t("lockscreen.editor.actions.extract_layer", "Extract Layer"))
    }

    function toggleGroupCollapse(groupId) {
        var newArr = objects.slice()
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === groupId) {
                newArr[i].collapsed = !newArr[i].collapsed
                break
            }
        }
        objects = newArr
    }

    function toggleGroupMask(groupId) {
        var newArr = objects.slice()
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === groupId) {
                newArr[i].isMaskGroup = !newArr[i].isMaskGroup
                break
            }
        }
        objects = newArr
    }

    function setShapeType(newType) {
        shapeType = newType
        if (newType === "circle") {
            var d = Math.max(baseWidth, baseHeight)
            baseWidth = d
            baseHeight = d
            scaleX = 1.0
            scaleY = 1.0
            activeContentWidth = d
            activeContentHeight = d
        }
        syncToSelectedObject()
    }

    function setUniformRadius(r) {
        radiusUniform = Math.max(0, Math.min(300, r))
        radiusTopLeft = radiusUniform
        radiusTopRight = radiusUniform
        radiusBottomRight = radiusUniform
        radiusBottomLeft = radiusUniform
        syncToSelectedObject()
    }

    function setCornerRadius(corner, r) {
        var val = Math.max(0, Math.min(300, r))
        if (corner === "tl") radiusTopLeft = val
        else if (corner === "tr") radiusTopRight = val
        else if (corner === "br") radiusBottomRight = val
        else if (corner === "bl") radiusBottomLeft = val
        syncToSelectedObject()
    }

    function setHoverPressEffects(val) {
        hoverPressEffects = val
        syncToSelectedObject()
    }

    function setAutoFingerprintIcon(val) {
        autoFingerprintIcon = val
        syncToSelectedObject()
    }

    function setPowerAction(val) {
        powerAction = val
        var icon = "shutdown.svg"
        var newType = "power_shutdown"
        var newDefaultName = I18n.t("lockscreen.widgets.unnamed_power_shutdown", "Shut Down Button")
        if (val === "reboot") {
            icon = "reboot.svg"
            newType = "power_reboot"
            newDefaultName = I18n.t("lockscreen.widgets.unnamed_power_reboot", "Reboot Button")
        } else if (val === "suspend") {
            icon = "suspend.svg"
            newType = "power_suspend"
            newDefaultName = I18n.t("lockscreen.widgets.unnamed_power_suspend", "Suspend Button")
        } else if (val === "logout") {
            icon = "logout.svg"
            newType = "power_logout"
            newDefaultName = I18n.t("lockscreen.widgets.unnamed_power_logout", "Log Out Button")
        }
        iconName = icon
        if (root.type !== newType) root.type = newType
        if (selectedObject && WidgetRegistry.isPowerButton(selectedObject.type)) {
            selectedObject.type = newType
            var curName = selectedObject.name || ""
            if (curName === "" || curName.indexOf("Botón ") === 0
                || curName === I18n.t("lockscreen.widgets.unnamed_power_shutdown", "Shut Down Button")
                || curName === I18n.t("lockscreen.widgets.unnamed_power_reboot", "Reboot Button")
                || curName === I18n.t("lockscreen.widgets.unnamed_power_suspend", "Suspend Button")
                || curName === I18n.t("lockscreen.widgets.unnamed_power_logout", "Log Out Button")
                || curName === I18n.t("lockscreen.widgets.unnamed_power_button", "Power Button")) {
                selectedObject.name = newDefaultName
            }
        }
        syncToSelectedObject()
        commitObjectsNow()
        commitAction(I18n.t("lockscreen.editor.actions.change_action", "Change Action to %1").replace("%1", val))
    }

    function setHideWhenNoCover(val) {
        hideWhenNoCover = val
        syncToSelectedObject()
        commitObjectsNow()
        commitAction(I18n.t("lockscreen.editor.actions.toggle_auto_hide_cover", "Toggle Auto-Hide Cover"))
    }

    function setHideWhenNoMedia(val) {
        hideWhenNoMedia = val
        if (val) {
            visibleCondition = "hasMedia"
        } else if (visibleCondition === "hasMedia") {
            visibleCondition = ""
        }
        syncToSelectedObject()
        commitObjectsNow()
        commitAction(I18n.t("lockscreen.editor.actions.toggle_auto_hide_media", "Toggle Auto-Hide Playback"))
    }

    function setVisibleCondition(val) {
        visibleCondition = val
        if (val === "hasMedia") {
            hideWhenNoMedia = true
        } else if (val !== "") {
            hideWhenNoMedia = false
        }
        syncToSelectedObject()
        commitObjectsNow()
        commitAction(I18n.t("lockscreen.editor.actions.change_vis_cond", "Change Visibility Condition"))
    }

    function setMediaAction(val) {
        mediaAction = val
        var icon = "play.svg"
        var newType = "media_play_pause"
        var newDefaultName = I18n.t("lockscreen.widgets.unnamed_media_play_pause", "Play / Pause")
        if (val === "prev") {
            icon = "skip-back.svg"
            newType = "media_prev"
            newDefaultName = I18n.t("lockscreen.widgets.unnamed_media_prev", "Previous Track")
        } else if (val === "next") {
            icon = "skip-forward.svg"
            newType = "media_next"
            newDefaultName = I18n.t("lockscreen.widgets.unnamed_media_next", "Next Track")
        } else if (val === "shuffle") {
            icon = "shuffle.svg"
            newType = "media_shuffle"
            newDefaultName = I18n.t("lockscreen.widgets.unnamed_media_shuffle", "Shuffle Mode")
        } else if (val === "loop") {
            icon = "repeat.svg"
            newType = "media_loop"
            newDefaultName = I18n.t("lockscreen.widgets.unnamed_media_loop", "Repeat Mode")
        }
        iconName = icon
        if (root.type !== newType) root.type = newType
        if (selectedObject && WidgetRegistry.isMediaButton(selectedObject.type)) {
            selectedObject.type = newType
            var curName = selectedObject.name || ""
            if (curName === "" || curName.indexOf("Botón ") === 0
                || curName === I18n.t("lockscreen.widgets.unnamed_media_play_pause", "Play / Pause")
                || curName === I18n.t("lockscreen.widgets.unnamed_media_prev", "Previous Track")
                || curName === I18n.t("lockscreen.widgets.unnamed_media_next", "Next Track")
                || curName === I18n.t("lockscreen.widgets.unnamed_media_shuffle", "Shuffle Mode")
                || curName === I18n.t("lockscreen.widgets.unnamed_media_loop", "Repeat Mode")) {
                selectedObject.name = newDefaultName
            }
        }
        syncToSelectedObject()
        commitObjectsNow()
        commitAction(I18n.t("lockscreen.editor.actions.change_media_action", "Change Media Action to %1").replace("%1", val))
    }

    function resetActiveObjectTransform() {
        if (!selectedObject) return
        patchSelectedObject({
            scaleX: 1.0, scaleY: 1.0, uniformScale: 1.0, rotation: 0.0,
            pivotX: 0.5, pivotY: 0.5,
            perspectiveX: 0.0, perspectiveY: 0.0, perspectiveDistance: 800.0,
            elementOpacity: 1.0
        }, true)
        commitAction(I18n.t("lockscreen.editor.actions.reset_transform", "Reset Transform"))
    }

    function setPivotKeepVisualPosition(newPivotX, newPivotY) {
        if (!selectedObject) return
        var pX1 = Number(Number(newPivotX).toFixed(3))
        var pY1 = Number(Number(newPivotY).toFixed(3))
        if (isNaN(pX1)) pX1 = 0.5
        if (isNaN(pY1)) pY1 = 0.5

        if (!keepVisualPosOnPivotEdit) {
            pivotX = pX1
            pivotY = pY1
            syncToSelectedObject(true)
            return
        }

        var pX0 = pivotX ?? 0.5
        var pY0 = pivotY ?? 0.5
        if (Math.abs(pX1 - pX0) < 0.0001 && Math.abs(pY1 - pY0) < 0.0001) return

        var sW = (screenWidth > 0) ? screenWidth : 1920
        var sH = (screenHeight > 0) ? screenHeight : 1080

        var curObj = selectedObject
        var curGrp = curObj.groupId ? getObjectById(curObj.groupId) : null
        var pWorld = curGrp ? getObjectWorldCenter(curGrp) : null
        var sMon = Math.max(0.01, LockGeometry.getEffectiveMonitorScale(curObj, curGrp, sW, sH, root))
        var gSx = pWorld ? pWorld.scaleX : 1.0
        var gSy = pWorld ? pWorld.scaleY : 1.0
        var w = (activeContentWidth > 0 ? activeContentWidth : (baseWidth ?? 240)) * (scaleX ?? 1.0) * (uniformScale ?? 1.0) * gSx * sMon
        var h = (activeContentHeight > 0 ? activeContentHeight : (baseHeight ?? 160)) * (scaleY ?? 1.0) * (uniformScale ?? 1.0) * gSy * sMon
        var rotRad = (rotation ?? 0.0) * (Math.PI / 180.0)

        var uDx = (pX1 - pX0) * w
        var uDy = (pY1 - pY0) * h
        var deltaWorldX = uDx * Math.cos(rotRad) - uDy * Math.sin(rotRad)
        var deltaWorldY = uDx * Math.sin(rotRad) + uDy * Math.cos(rotRad)

        if (curObj.groupId) {
            if (pWorld) {
                var pMon = (pWorld.monScale !== undefined) ? Math.max(0.01, pWorld.monScale) : sMon
                var invPRad = -pWorld.rot * (Math.PI / 180.0)
                var localDx = (deltaWorldX * Math.cos(invPRad) - deltaWorldY * Math.sin(invPRad)) / Math.max(0.001, pWorld.scaleX * pMon)
                var localDy = (deltaWorldX * Math.sin(invPRad) + deltaWorldY * Math.cos(invPRad)) / Math.max(0.001, pWorld.scaleY * pMon)
                groupOffsetX = Math.round(groupOffsetX + localDx)
                groupOffsetY = Math.round(groupOffsetY + localDy)
            } else {
                groupOffsetX = Math.round(groupOffsetX + deltaWorldX / sMon)
                groupOffsetY = Math.round(groupOffsetY + deltaWorldY / sMon)
            }
        } else {
            var curScreenX = posX_ratio * sW
            var curScreenY = posY_ratio * sH
            var nextScreenX = curScreenX + deltaWorldX
            var nextScreenY = curScreenY + deltaWorldY
            posX_ratio = Number((nextScreenX / sW).toFixed(4))
            posY_ratio = Number((nextScreenY / sH).toFixed(4))
            if (positionMode === "anchor") {
                var pMonScale = Math.max(0.01, LockGeometry.getEffectiveMonitorScale(curObj, null, sW, sH, root))
                var pOff = LockGeometry.computeAnchorOffsetsFromPos(nextScreenX, nextScreenY, anchorX, anchorY, sW, sH, pMonScale)
                anchorOffsetX = pOff.x
                anchorOffsetY = pOff.y
            }
            posX = Math.round(nextScreenX)
            posY = Math.round(nextScreenY)
        }

        pivotX = pX1
        pivotY = pY1
        syncToSelectedObject(true)
    }

    function resetActiveObjectPerspective() {
        var obj = selectedObject
        if (!obj) return
        perspectiveX = 0.0
        perspectiveY = 0.0
        perspectiveDistance = 800.0
        syncToSelectedObject(true)
        commitAction(I18n.t("lockscreen.editor.actions.reset_perspective", "Reset Perspective"))
    }

    function addNewClock() {
        addNewObject("clock")
    }
    function renameObject(id, newName) {
        if (!newName || !newName.trim()) return
        var trimmed = newName.trim()
        var obj = getObjectById(id)
        if (!obj) return
        obj.name = trimmed
        notifyObjectUpdated([id], true, true)
        if (selectedObjectId === id) {
            syncFromSelectedObject()
        }
    }

    function deleteGroupAndChildren(groupId) {
        if (!groupId) return
        var toDelete = {}
        toDelete[groupId] = true
        var changed = true
        var guard = 0
        while (changed && guard++ < 64) {
            changed = false
            for (var i = 0; i < objects.length; i++) {
                var oItem = objects[i]
                if (oItem && oItem.groupId && toDelete[oItem.groupId] && !toDelete[oItem.id]) {
                    toDelete[oItem.id] = true
                    changed = true
                }
            }
        }
        var newArr = []
        for (var j = 0; j < objects.length; j++) {
            var o = objects[j]
            if (!toDelete[o.id]) {
                if (o.isMask) {
                    var targets = o.maskTargetIds ? o.maskTargetIds.filter(function(tid) { return !toDelete[tid] }) : (o.maskTargetId && !toDelete[o.maskTargetId] ? [o.maskTargetId] : [])
                    o = Object.assign({}, o)
                    o.maskTargetIds = targets
                    o.maskTargetId = targets.length > 0 ? targets[0] : null
                    if (targets.length === 0) o.isMask = false
                }
                newArr.push(o)
            }
        }
        objects = newArr
        selectedObjectId = objects.length > 0 ? objects[0].id : ""
        selectedObjectIds = selectedObjectId ? [selectedObjectId] : []
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction(I18n.t("lockscreen.editor.actions.delete_group", "Delete Group"))
    }

    function removeObject(id) {
        var targetObj = getObjectById(id)
        if (targetObj && targetObj.type === "group") {
            ungroupObject(id)
            return
        }
        removeFromGroup(id)
        var newArr = []
        for (var i = 0; i < objects.length; i++) {
            var obj = objects[i]
            if (obj.id !== id) {
                if (obj.isMask) {
                    var targets = obj.maskTargetIds ? obj.maskTargetIds.filter(function(tid) { return tid !== id }) : (obj.maskTargetId && obj.maskTargetId !== id ? [obj.maskTargetId] : [])
                    obj = Object.assign({}, obj)
                    obj.maskTargetIds = targets
                    obj.maskTargetId = targets.length > 0 ? targets[0] : null
                    if (targets.length === 0) obj.isMask = false
                }
                newArr.push(obj)
            }
        }
        objects = newArr
        if (selectedObjectIds && selectedObjectIds.indexOf(id) !== -1) {
            selectedObjectIds = selectedObjectIds.filter(function(x) { return x !== id })
        }
        if (selectedObjectId === id) {
            selectedObjectId = objects.length > 0 ? objects[0].id : ""
        }
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction(I18n.t("lockscreen.editor.actions.delete_element", "Delete Element"))
    }

    function removeSelectedObjects() {
        var toRemove = (selectedObjectIds && selectedObjectIds.length > 0)
            ? selectedObjectIds.slice()
            : (selectedObjectId ? [selectedObjectId] : [])
        if (toRemove.length === 0) return

        var toDelete = {}
        for (var t = 0; t < toRemove.length; t++) {
            toDelete[toRemove[t]] = true
        }

        // Expand any selected groups to include all nested descendants
        var changed = true
        while (changed) {
            changed = false
            for (var d = 0; d < objects.length; d++) {
                var candidate = objects[d]
                if (!toDelete[candidate.id] && candidate.groupId && toDelete[candidate.groupId]) {
                    toDelete[candidate.id] = true
                    changed = true
                }
            }
        }

        // Detach deleted top-level targets from surviving parent groups
        for (var r = 0; r < toRemove.length; r++) {
            var objRef = getObjectById(toRemove[r])
            if (objRef && objRef.groupId && !toDelete[objRef.groupId]) {
                removeFromGroup(toRemove[r])
            }
        }

        var newArr = []
        for (var i = 0; i < objects.length; i++) {
            var obj = objects[i]
            if (!toDelete[obj.id]) {
                if (obj.isMask) {
                    var targets = obj.maskTargetIds ? obj.maskTargetIds.filter(function(tid) { return !toDelete[tid] }) : (obj.maskTargetId && !toDelete[obj.maskTargetId] ? [obj.maskTargetId] : [])
                    obj = Object.assign({}, obj)
                    obj.maskTargetIds = targets
                    obj.maskTargetId = targets.length > 0 ? targets[0] : null
                    if (targets.length === 0) obj.isMask = false
                }
                newArr.push(obj)
            }
        }
        objects = newArr
        selectedObjectIds = []
        selectedObjectId = objects.length > 0 ? objects[0].id : ""
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction(I18n.t("lockscreen.editor.actions.delete_elements", "Delete Elements"))
    }

    function duplicateSelectedObjects() {
        var targets = (selectedObjectIds && selectedObjectIds.length > 0) ? selectedObjectIds.slice() : (selectedObjectId ? [selectedObjectId] : [])
        if (targets.length === 0) return

        console.log("[Editor] Duplicating targets: " + JSON.stringify(targets))
        var prevClipboard = clipboardObjects ? clipboardObjects.slice() : []
        copySelectedObjects()
        pasteObjects()
        clipboardObjects = prevClipboard
    }

    function duplicateObject(id) {
        if (!id) return
        selectedObjectId = id
        selectedObjectIds = [id]
        syncFromSelectedObject()
        duplicateSelectedObjects()
    }

    function moveLayerUp(id) {
        var idx = -1
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].id === id) { idx = i; break }
        }
        if (idx < 0) return
        var obj = objects[idx]
        var newArr = objects.slice()

        if (obj.groupId) {
            var targetIdx = -1
            for (var k = idx + 1; k < newArr.length; k++) {
                if (newArr[k].groupId === obj.groupId) {
                    targetIdx = k
                    break
                }
            }
            if (targetIdx === -1) return
            var item = newArr.splice(idx, 1)[0]
            newArr.splice(targetIdx, 0, item)
        } else {
            var clusterIds = [obj.id]
            if (obj.type === "group") {
                for (var c = 0; c < newArr.length; c++) {
                    if (newArr[c].groupId === obj.id) clusterIds.push(newArr[c].id)
                }
            }
            var maxClusterIdx = -1
            for (var m = 0; m < newArr.length; m++) {
                if (clusterIds.indexOf(newArr[m].id) !== -1 && m > maxClusterIdx) {
                    maxClusterIdx = m
                }
            }
            var nextTopLevelIdx = -1
            for (var n = maxClusterIdx + 1; n < newArr.length; n++) {
                if (!newArr[n].groupId) {
                    nextTopLevelIdx = n
                    break
                }
            }
            if (nextTopLevelIdx === -1) return
            var insertAfterIdx = nextTopLevelIdx
            if (newArr[nextTopLevelIdx].type === "group") {
                var nextGrpId = newArr[nextTopLevelIdx].id
                for (var g = nextTopLevelIdx + 1; g < newArr.length; g++) {
                    if (newArr[g].groupId === nextGrpId && g > insertAfterIdx) {
                        insertAfterIdx = g
                    }
                }
            }
            var targetAnchorObj = newArr[insertAfterIdx]
            var clusterItems = []
            var remaining = []
            for (var r = 0; r < newArr.length; r++) {
                if (clusterIds.indexOf(newArr[r].id) !== -1) {
                    clusterItems.push(newArr[r])
                } else {
                    remaining.push(newArr[r])
                }
            }
            var newInsertIdx = remaining.indexOf(targetAnchorObj) + 1
            remaining.splice.apply(remaining, [newInsertIdx, 0].concat(clusterItems))
            newArr = remaining
        }

        for (var j = 0; j < newArr.length; j++) {
            newArr[j].zIndex = j + 1
        }
        objects = newArr
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction(I18n.t("lockscreen.editor.actions.layer_up", "Bring Layer Forward"))
    }

    function moveLayerDown(id) {
        var idx = -1
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].id === id) { idx = i; break }
        }
        if (idx < 0) return
        var obj = objects[idx]
        var newArr = objects.slice()

        if (obj.groupId) {
            var targetIdx = -1
            for (var k = idx - 1; k >= 0; k--) {
                if (newArr[k].groupId === obj.groupId) {
                    targetIdx = k
                    break
                }
            }
            if (targetIdx === -1) return
            var item = newArr.splice(idx, 1)[0]
            newArr.splice(targetIdx, 0, item)
        } else {
            var clusterIds = [obj.id]
            if (obj.type === "group") {
                for (var c = 0; c < newArr.length; c++) {
                    if (newArr[c].groupId === obj.id) clusterIds.push(newArr[c].id)
                }
            }
            var minClusterIdx = newArr.length
            for (var m = 0; m < newArr.length; m++) {
                if (clusterIds.indexOf(newArr[m].id) !== -1 && m < minClusterIdx) {
                    minClusterIdx = m
                }
            }
            var prevTopLevelIdx = -1
            for (var n = minClusterIdx - 1; n >= 0; n--) {
                if (!newArr[n].groupId) {
                    prevTopLevelIdx = n
                    break
                }
            }
            if (prevTopLevelIdx === -1) return
            var insertBeforeObj = newArr[prevTopLevelIdx]
            var clusterItems = []
            var remaining = []
            for (var r = 0; r < newArr.length; r++) {
                if (clusterIds.indexOf(newArr[r].id) !== -1) {
                    clusterItems.push(newArr[r])
                } else {
                    remaining.push(newArr[r])
                }
            }
            var newInsertIdx = remaining.indexOf(insertBeforeObj)
            remaining.splice.apply(remaining, [newInsertIdx, 0].concat(clusterItems))
            newArr = remaining
        }

        for (var j = 0; j < newArr.length; j++) {
            newArr[j].zIndex = j + 1
        }
        objects = newArr
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction(I18n.t("lockscreen.editor.actions.layer_down", "Send Layer Backward"))
    }

    function bringToFront(id) {
        var targetId = id || selectedObjectId
        if (!targetId) return
        var idx = -1
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].id === targetId) { idx = i; break }
        }
        if (idx < 0) return
        var obj = objects[idx]
        var newArr = objects.slice()

        if (obj.groupId) {
            var targetIdx = -1
            for (var k = newArr.length - 1; k >= 0; k--) {
                if (newArr[k].groupId === obj.groupId) {
                    targetIdx = k
                    break
                }
            }
            if (targetIdx > idx) {
                var item = newArr.splice(idx, 1)[0]
                newArr.splice(targetIdx, 0, item)
            }
        } else {
            var clusterIds = [obj.id]
            if (obj.type === "group") {
                for (var c = 0; c < newArr.length; c++) {
                    if (newArr[c].groupId === obj.id) clusterIds.push(newArr[c].id)
                }
            }
            var clusterItems = []
            var remaining = []
            for (var r = 0; r < newArr.length; r++) {
                if (clusterIds.indexOf(newArr[r].id) !== -1) {
                    clusterItems.push(newArr[r])
                } else {
                    remaining.push(newArr[r])
                }
            }
            newArr = remaining.concat(clusterItems)
        }

        for (var j = 0; j < newArr.length; j++) {
            newArr[j].zIndex = j + 1
        }
        objects = newArr
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction(I18n.t("lockscreen.editor.actions.bring_front", "Bring to Front"))
    }

    function sendToBack(id) {
        var targetId = id || selectedObjectId
        if (!targetId) return
        var idx = -1
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].id === targetId) { idx = i; break }
        }
        if (idx < 0) return
        var obj = objects[idx]
        var newArr = objects.slice()

        if (obj.groupId) {
            var targetIdx = -1
            for (var k = 0; k < newArr.length; k++) {
                if (newArr[k].groupId === obj.groupId) {
                    targetIdx = k
                    break
                }
            }
            if (targetIdx !== -1 && targetIdx < idx) {
                var item = newArr.splice(idx, 1)[0]
                newArr.splice(targetIdx, 0, item)
            }
        } else {
            var clusterIds = [obj.id]
            if (obj.type === "group") {
                for (var c = 0; c < newArr.length; c++) {
                    if (newArr[c].groupId === obj.id) clusterIds.push(newArr[c].id)
                }
            }
            var clusterItems = []
            var remaining = []
            for (var r = 0; r < newArr.length; r++) {
                if (clusterIds.indexOf(newArr[r].id) !== -1) {
                    clusterItems.push(newArr[r])
                } else {
                    remaining.push(newArr[r])
                }
            }
            newArr = clusterItems.concat(remaining)
        }

        for (var j = 0; j < newArr.length; j++) {
            newArr[j].zIndex = j + 1
        }
        objects = newArr
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction(I18n.t("lockscreen.editor.actions.send_back", "Send to Back"))
    }

    function toggleObjectVisibility(id) {
        var targetId = id || selectedObjectId
        if (!targetId) return
        var obj = getObjectById(targetId)
        if (!obj) return
        obj.visible = !obj.visible
        notifyObjectUpdated([targetId], true, true)
        syncFromSelectedObject()
        commitAction(I18n.t("lockscreen.editor.actions.toggle_visibility", "Toggle Visibility"))
    }

    function toggleObjectLock(id) {
        var targetId = id || selectedObjectId
        if (!targetId) return
        var obj = getObjectById(targetId)
        if (!obj) return
        obj.locked = !obj.locked
        notifyObjectUpdated([targetId], true, true)
        syncFromSelectedObject()
        commitAction(I18n.t("lockscreen.editor.actions.toggle_lock", "Toggle Lock"))
    }

    property real activeContentWidth: 320
    property real activeContentHeight: 130

    // Propiedades Reactivas del Objeto Activo
    property bool isSyncing: false

    property real posX_ratio: 0.5
    property real posY_ratio: 0.38
    property real posX: 960
    property real posY: 410
    property bool _internalPosUpdating: false

    function _syncEditorPosForViewportChange() {
        if (_internalPosUpdating || isSyncing || screenWidth <= 0 || screenHeight <= 0) return
        _internalPosUpdating = true
        if (selectedObject) {
            var worldPos = selectedObject.groupId
                ? LockGeometry.getObjectWorldPos(selectedObject, screenWidth, screenHeight, root, false)
                : LockGeometry.resolveTopLevelPos(selectedObject, true, screenWidth, screenHeight, root, false)
            var rx = Number((worldPos.x / screenWidth).toFixed(4))
            var ry = Number((worldPos.y / screenHeight).toFixed(4))
            if (Math.abs(rx - posX_ratio) > 0.0001) posX_ratio = rx
            if (Math.abs(ry - posY_ratio) > 0.0001) posY_ratio = ry
            var px = Math.round(worldPos.x)
            var py = Math.round(worldPos.y)
            if (posX !== px) posX = px
            if (posY !== py) posY = py
        } else {
            var dx = Math.round(posX_ratio * screenWidth)
            var dy = Math.round(posY_ratio * screenHeight)
            if (posX !== dx) posX = dx
            if (posY !== dy) posY = dy
        }
        _internalPosUpdating = false
    }

    onScreenWidthChanged: _syncEditorPosForViewportChange()
    onScreenHeightChanged: _syncEditorPosForViewportChange()

    onPosX_ratioChanged: {
        if (!_internalPosUpdating && screenWidth > 0) {
            _internalPosUpdating = true
            var px = Math.round(posX_ratio * screenWidth)
            if (posX !== px) posX = px
            _internalPosUpdating = false
        }
    }
    onPosY_ratioChanged: {
        if (!_internalPosUpdating && screenHeight > 0) {
            _internalPosUpdating = true
            var py = Math.round(posY_ratio * screenHeight)
            if (posY !== py) posY = py
            _internalPosUpdating = false
        }
    }

    function setDragScreenPosition(pxX, pxY, ratioX, ratioY) {
        _internalPosUpdating = true
        var rx = Number(ratioX.toFixed(4))
        var ry = Number(ratioY.toFixed(4))
        if (Math.abs(rx - posX_ratio) > 0.0001) posX_ratio = rx
        if (Math.abs(ry - posY_ratio) > 0.0001) posY_ratio = ry
        var nx = Math.round(pxX)
        var ny = Math.round(pxY)
        if (posX !== nx) posX = nx
        if (posY !== ny) posY = ny
        _internalPosUpdating = false
        syncToSelectedObject()
    }

    onPosXChanged: {
        if (!isSyncing && !_internalPosUpdating && screenWidth > 0) {
            _internalPosUpdating = true
            var r = Number((posX / screenWidth).toFixed(4))
            if (Math.abs(r - posX_ratio) > 0.0001) posX_ratio = r
            if (positionMode === "anchor" && (!selectedObject || !selectedObject.groupId)) {
                var monScaleX = Math.max(0.01, LockGeometry.getEffectiveMonitorScale(selectedObject, null, screenWidth, screenHeight, root))
                var offX = LockGeometry.computeAnchorOffsetsFromPos(posX, posY, anchorX, anchorY, screenWidth, screenHeight, monScaleX).x
                if (anchorOffsetX !== offX) anchorOffsetX = offX
            }
            _internalPosUpdating = false
        }
        syncToSelectedObject()
    }
    onPosYChanged: {
        if (!isSyncing && !_internalPosUpdating && screenHeight > 0) {
            _internalPosUpdating = true
            var r = Number((posY / screenHeight).toFixed(4))
            if (Math.abs(r - posY_ratio) > 0.0001) posY_ratio = r
            if (positionMode === "anchor" && (!selectedObject || !selectedObject.groupId)) {
                var monScaleY = Math.max(0.01, LockGeometry.getEffectiveMonitorScale(selectedObject, null, screenWidth, screenHeight, root))
                var offY = LockGeometry.computeAnchorOffsetsFromPos(posX, posY, anchorX, anchorY, screenWidth, screenHeight, monScaleY).y
                if (anchorOffsetY !== offY) anchorOffsetY = offY
            }
            _internalPosUpdating = false
        }
        syncToSelectedObject()
    }
    property real baseWidth: 320
    property real baseHeight: 130
    property real scaleX: 1.0
    property real scaleY: 1.0
    property real uniformScale: 1.0
    property real rotation: 0.0
    property real perspectiveX: 0.0
    property real perspectiveY: 0.0
    property real perspectiveDistance: 800.0
    property real elementOpacity: 1.0
    property real pivotX: 0.5
    property real pivotY: 0.5
    property bool keepVisualPosOnPivotEdit: true
    property string type: "clock"
    property alias objectType: root.type
    property int dateFormat: 0
    property string customContent: "Quickshell Lockscreen"

    // Propiedades de Formas Geométricas
    property string shapeType: "rectangle"
    property real radiusUniform: 16.0
    property bool radiusIndependent: false
    property real radiusTopLeft: 16.0
    property real radiusTopRight: 16.0
    property real radiusBottomRight: 16.0
    property real radiusBottomLeft: 16.0
    property real fillAlpha: 1.0
    property int polygonSides: 3
    property real polygonRadius: 0.0
    property real circleStart: 0.0
    property real circleSweep: 360.0
    property real circleRatio: 0.0
    property int starPoints: 5
    property real starRatio: 0.382
    property real starRadius: 0.0
    property real glyphOffsetY: 0.0
    property real glyphOffsetX: 0.0

    // Propiedades de Parallax y Grupos/Máscaras
    property bool parallaxFollow: false
    property real parallaxFactor: 1.0
    property bool isMaskGroup: false
    property bool isMask: false
    property string maskTargetId: ""
    property var maskTargetIds: []
    property bool maskCollapsed: false
    property string maskMode: "cutout"
    property bool showMaskConnections: false
    property string maskModelName: "birefnet-general"
    property bool invertMask: false
    property real maskChoke: 1.5
    property real maskFeather: 0.0
    property string depthCutoutMode: "normal"
    property int depthCutoutThreshold: 50
    property string groupId: ""
    property real groupOffsetX: 0
    property real groupOffsetY: 0
    property real groupWidth: 200
    property real groupHeight: 200
    property string groupLayoutMode: "none"
    property int groupLayoutGap: 16
    property string groupLayoutAlign: "center"

    property int fontChoice: 0
    property bool useSystemFont: false
    property string customFontFamily: ""
    property int fontWeight: Font.Bold
    property bool fontItalic: false
    property real baseFontSize: 110
    property int timeFormat: 0
    property real letterSpacing: 0.0
    property string textAlign: "center"
    property string iconName: "send.svg"
    property string progressSource: "mediaProgress"
    property string progressStyle: "bar"
    property real progressThickness: 8.0
    property bool progressShowLabel: true
    property string statusKind: "wifi"
    property bool hideWhenEmpty: false
    property bool hoverPressEffects: true
    property bool autoFingerprintIcon: true
    property string powerAction: "shutdown"
    property string mediaAction: "play_pause"
    property bool hideWhenNoCover: false
    property bool hideWhenNoMedia: false
    property string visibleCondition: ""

    property string textColorChoice: "text"
    property bool isCustomColor: false
    property real customHue: 0.0
    property real customSat: 0.0
    property real customVal: 1.0
    property string customHex: "#ffffff"

    property bool strokeEnabled: false
    property real strokeWidth: 2.0
    property string strokeColorChoice: "black"
    property bool isCustomStrokeColor: false
    property real customStrokeHue: 0.0
    property real customStrokeSat: 0.0
    property real customStrokeVal: 0.0
    property string customStrokeHex: "#000000"

    property var gradient: LockGradientUtils.createDefaultGradient("accent", "color4")
    property var strokeGradient: LockGradientUtils.createDefaultGradient("accent", "text")
    property string activeGradientTarget: "fill"
    property int selectedGradientStopIndex: 0
    property bool gradientInspectorOpen: false
    property bool gradientGizmoVisible: true
    property var copiedGradient: null
    property string _lastGradientSyncId: ""
    readonly property bool gradientHandlesVisible: {
        if (!selectedObject || selectedObject.type === "wallpaper_mask" || selectedObject.type === "group") return false
        if (!hudVisible || !panelVisible || inspectorUtilityMode !== "" || activeObjectTab !== 0 || !gradientInspectorOpen || !gradientGizmoVisible) return false
        if (activeGradientTarget === "stroke") {
            return strokeEnabled && Boolean(strokeGradient && strokeGradient.enabled)
        }
        return Boolean(gradient && gradient.enabled)
    }

    function copyGradient(targetName) {
        var isStroke = (targetName === "stroke")
        var src = isStroke ? strokeGradient : gradient
        if (!src) return
        copiedGradient = LockGradientUtils.clone(src, "accent", isStroke ? "text" : "color4")
    }

    function pasteGradient(targetName) {
        if (!copiedGradient || !selectedObject) return
        var isStroke = (targetName === "stroke")
        var fbB = isStroke ? "text" : "color4"
        var cloned = LockGradientUtils.clone(copiedGradient, "accent", fbB)
        cloned.enabled = true
        if (isStroke) {
            strokeGradient = cloned
            activeGradientTarget = "stroke"
        } else {
            gradient = cloned
            activeGradientTarget = "fill"
        }
        selectedGradientStopIndex = 0
        gradientInspectorOpen = true
        syncToSelectedObject(true)
        pushHistorySnapshotDebounced(isStroke ? I18n.t("lockscreen.editor.actions.paste_stroke_gradient", "Paste Border Gradient") : I18n.t("lockscreen.editor.actions.paste_gradient", "Paste Gradient"))
    }

    property bool shadowEnabled: false
    property real shadowOffsetX: 4.0
    property real shadowOffsetY: 6.0
    property real shadowBlur: 0.5
    property string shadowColorChoice: "black"
    property bool isCustomShadowColor: false
    property real customShadowHue: 0.0
    property real customShadowSat: 0.0
    property real customShadowVal: 0.0
    property real customShadowAlpha: 0.85
    property string customShadowHex: "#000000"

    property bool blurEnabled: false
    property real blurAmount: 0.85
    property real blurMax: 48.0
    property real glassTintOpacity: 0.35

    property bool liquidGlassEnabled: false
    property real liquidBezel: 18.0
    property real liquidThickness: 24.0
    property real liquidIor: 1.5
    property real liquidDispersion: 0.06
    property real liquidFrost: 1.5
    property real liquidSaturation: 1.25
    property real liquidRim: 0.75
    property real liquidLightAngle: 315.0
    property real liquidTintAmount: 0.12

    // Propiedades de Formas de Contraseña
    property bool useCustomShapes: false
    property string glyphGroupId: ""
    property string glyphDistribution: "cycle"
    property real glyphSize: 14
    property real glyphSpacing: 10

    // Propiedades de Feedback de Autenticación
    property color authWrongPasswordColor: Theme.danger ?? "#ff5555"
    property color authCapsLockColor: Theme.warning ?? "#f5a97f"
    property color authActionRequiredColor: Theme.warning ?? "#fab387"
    property bool authShakeOnFail: true
    property string authPreviewState: "fail"
    property string authWrongPasswordText: ""
    property string authCapsLockText: ""
    property string authActionRequiredText: ""
    property bool isPasswordShapesGroup: false
    property string passwordInputId: ""
    property string templateGroupId: ""
    property string flowDirection: "top_to_bottom"
    property real cardSpacing: 10
    property int maxItems: 10
    property string stackEffect: "list"
    property string dismissMode: "swipe"
    property real swipeThreshold: 0.35
    property string privacyOverride: "inherit"
    property string notifImageRole: "appIcon"
    property bool isNotifTemplateGroup: false

    /**
     * Comprueba recursivamente si un objeto o cualquiera de sus ancestros pertenece
     * al grupo especial 'Formas de Contraseña'.
     * @param {string} id - ID del objeto a evaluar.
     * @returns {bool} True si desciende directa o indirectamente del grupo especial.
     */
    function isInsidePasswordGroup(id) {
        if (!id) return false
        var obj = getObjectById(id)
        if (!obj) return false
        var cur = obj
        var depth = 0
        while (cur && cur.groupId && depth < 20) {
            depth++
            var parentObj = getObjectById(cur.groupId)
            if (parentObj && (parentObj.isPasswordShapesGroup || parentObj.name === "Formas de Contraseña" || (glyphGroupId !== "" && parentObj.id === glyphGroupId))) {
                return true
            }
            cur = parentObj
        }
        return false
    }

    /** Propiedad reactiva: true si el objeto actualmente seleccionado está dentro del grupo de formas de contraseña */
    readonly property bool isSelectedInPasswordGroup: isInsidePasswordGroup(selectedObjectId)

    /**
     * Sincroniza las propiedades reactivas del EditorState desde el objeto actualmente seleccionado.
     */
    property int _dupUidSeq: 0

    function _syncObjectPositionsFromState(obj) {
        if (!obj) return
        if (obj.groupId) {
            obj.groupOffsetX = Math.round(groupOffsetX)
            obj.groupOffsetY = Math.round(groupOffsetY)
            var pGrp = getObjectById(obj.groupId)
            if (pGrp && screenWidth > 0 && screenHeight > 0) {
                var pPos = LockGeometry.getGroupWorldPos(pGrp, screenWidth, screenHeight, root, false)
                var pMonScale = (pPos.monScale !== undefined) ? pPos.monScale : 1.0
                var pGrpRot = pPos.rot * (Math.PI / 180.0)
                var unrotX = obj.groupOffsetX * pPos.scaleX * pMonScale
                var unrotY = obj.groupOffsetY * pPos.scaleY * pMonScale
                var absX = pPos.x + (unrotX * Math.cos(pGrpRot) - unrotY * Math.sin(pGrpRot))
                var absY = pPos.y + (unrotX * Math.sin(pGrpRot) + unrotY * Math.cos(pGrpRot))
                obj.posX_ratio = Number((absX / screenWidth).toFixed(4))
                obj.posY_ratio = Number((absY / screenHeight).toFixed(4))
            }
        } else {
            obj.positionMode = positionMode
            obj.anchorX = Number(anchorX.toFixed(3))
            obj.anchorY = Number(anchorY.toFixed(3))
            obj.anchorOffsetX = Number(anchorOffsetX.toFixed(1))
            obj.anchorOffsetY = Number(anchorOffsetY.toFixed(1))
            if (positionMode === "anchor" && screenWidth > 0 && screenHeight > 0) {
                var topPos = LockGeometry.resolveTopLevelPos(obj, true, screenWidth, screenHeight, root, false)
                obj.posX_ratio = Number((topPos.x / screenWidth).toFixed(4))
                obj.posY_ratio = Number((topPos.y / screenHeight).toFixed(4))
            } else {
                obj.posX_ratio = Number(posX_ratio.toFixed(4))
                obj.posY_ratio = Number(posY_ratio.toFixed(4))
            }
        }
    }

    function patchSelectedObject(patch, immediate) {
        if (!patch || typeof patch !== "object") return
        var prevSync = isSyncing
        isSyncing = true
        var changedKeys = []
        for (var k in patch) {
            if (Object.prototype.hasOwnProperty.call(patch, k) && root[k] !== undefined && root[k] !== patch[k]) {
                root[k] = patch[k]
                changedKeys.push(k)
            }
        }
        isSyncing = prevSync
        if (selectedObject && changedKeys.length > 0) {
            if (selectedObjectIds && selectedObjectIds.length > 1) {
                for (var ci = 0; ci < changedKeys.length; ci++) {
                    syncSinglePropToSelectedObject(changedKeys[ci], false)
                }
                if (immediate === true) {
                    commitObjectsNow()
                }
            } else {
                syncToSelectedObject(immediate === true)
            }
        }
    }

    function _setStateProp(k, val) {
        if (root[k] !== val) {
            root[k] = val
        }
    }

    property var mixedFields: ({})
    function isFieldMixed(propName) {
        return Boolean(mixedFields && mixedFields[propName])
    }

    function _recomputeMixedFields() {
        var ids = selectedObjectIds || []
        if (ids.length <= 1) {
            if (Object.keys(mixedFields).length > 0) mixedFields = ({})
            return
        }
        var objs = []
        for (var i = 0; i < ids.length; i++) {
            var o = getObjectById(ids[i])
            if (o) objs.push(o)
        }
        if (objs.length <= 1) {
            if (Object.keys(mixedFields).length > 0) mixedFields = ({})
            return
        }
        var nextMixed = {}
        var specs = EditorFieldMap.FIELD_SPECS
        for (var s = 0; s < specs.length; s++) {
            var sp = specs[s]
            var k = sp.key || sp.prop
            var refVal = (objs[0][k] !== undefined) ? objs[0][k] : sp.def
            for (var j = 1; j < objs.length; j++) {
                var v = (objs[j][k] !== undefined) ? objs[j][k] : sp.def
                if (v !== refVal) {
                    nextMixed[sp.prop] = true
                    break
                }
            }
        }
        mixedFields = nextMixed
    }

    function syncFromSelectedObject() {
        var obj = selectedObject
        if (!obj) {
            if (Object.keys(mixedFields).length > 0) mixedFields = ({})
            isSyncing = true
            for (var k in EditorFieldMap.NO_SELECTION_DEFAULTS) {
                _setStateProp(k, EditorFieldMap.NO_SELECTION_DEFAULTS[k])
            }
            _setStateProp("posX", Math.round(screenWidth / 2))
            _setStateProp("posY", Math.round(screenHeight * 0.38))
            for (var di = 0; di < EditorFieldMap.DICT_FIELDS.length; di++) {
                var dk = EditorFieldMap.DICT_FIELDS[di]
                if (!EditorFieldMap.shallowDictEqual(root[dk], ({}))) {
                    root[dk] = ({})
                }
            }
            isSyncing = false
            return
        }

        isSyncing = true
        _internalPosUpdating = true
        EditorFieldMap.syncFromObject(root, obj, Theme.danger, Theme.warning, Font.Bold, LockGradientUtils)
        _setStateProp("groupOffsetX", obj.groupOffsetX ?? 0)
        _setStateProp("groupOffsetY", obj.groupOffsetY ?? 0)
        if (obj.groupId) {
            var pGrp = getObjectById(obj.groupId)
            if (pGrp) {
                var pPos = LockGeometry.getGroupWorldPos(pGrp, screenWidth, screenHeight, root, false)
                var pMonScale = (pPos.monScale !== undefined) ? pPos.monScale : 1.0
                var pGrpRot = pPos.rot * (Math.PI / 180.0)
                var unrotX = (obj.groupOffsetX ?? 0) * pPos.scaleX * pMonScale
                var unrotY = (obj.groupOffsetY ?? 0) * pPos.scaleY * pMonScale
                var absX = pPos.x + (unrotX * Math.cos(pGrpRot) - unrotY * Math.sin(pGrpRot))
                var absY = pPos.y + (unrotX * Math.sin(pGrpRot) + unrotY * Math.cos(pGrpRot))
                var nextRX = screenWidth > 0 ? Number((absX / screenWidth).toFixed(4)) : 0.5
                var nextRY = screenHeight > 0 ? Number((absY / screenHeight).toFixed(4)) : 0.38
                _setStateProp("posX_ratio", nextRX)
                _setStateProp("posY_ratio", nextRY)
                _setStateProp("posX", Math.round(absX))
                _setStateProp("posY", Math.round(absY))
            } else {
                var rX = obj.posX_ratio ?? 0.5
                var rY = obj.posY_ratio ?? 0.38
                _setStateProp("posX_ratio", rX)
                _setStateProp("posY_ratio", rY)
                _setStateProp("posX", Math.round(rX * screenWidth))
                _setStateProp("posY", Math.round(rY * screenHeight))
            }
        } else {
            var topPos = LockGeometry.resolveTopLevelPos(obj, false, screenWidth, screenHeight, root, false)
            var rX2 = screenWidth > 0 ? Number((topPos.x / screenWidth).toFixed(4)) : (obj.posX_ratio ?? 0.5)
            var rY2 = screenHeight > 0 ? Number((topPos.y / screenHeight).toFixed(4)) : (obj.posY_ratio ?? 0.38)
            _setStateProp("posX_ratio", rX2)
            _setStateProp("posY_ratio", rY2)
            _setStateProp("posX", Math.round(topPos.x))
            _setStateProp("posY", Math.round(topPos.y))
        }
        _internalPosUpdating = false
        isSyncing = false
        _recomputeMixedFields()
    }

    function cloneObj(o) {
        if (!o || typeof o !== "object") return o
        var copy = Object.assign({}, o)
        if (copy.gradient !== undefined) copy.gradient = LockGradientUtils.clone(copy.gradient, "accent", "color4")
        if (copy.strokeGradient !== undefined) copy.strokeGradient = LockGradientUtils.clone(copy.strokeGradient, "accent", "text")
        return copy
    }

    Timer {
        id: commitObjectsTimer
        interval: 80
        repeat: false
        onTriggered: {
            var dirty = Object.keys(root._pendingDirtyIds)
            if (dirty.length > 0) {
                root.notifyObjectUpdated(dirty, false, false)
            }
            if (!root.isInteracting) {
                root.pushHistorySnapshotDebounced(I18n.t("lockscreen.editor.actions.modify_property", "Modify property"))
            }
        }
    }

    function commitObjectsNow(forceStructuralRebuild) {
        if (commitObjectsTimer.running) {
            commitObjectsTimer.stop()
        }
        if (forceStructuralRebuild === true) {
            _syncObjectsModel()
            return
        }
        var dirty = Object.keys(root._pendingDirtyIds)
        if (dirty.length === 0 && selectedObjectId && selectedObjectId !== "") {
            dirty = [selectedObjectId]
            var sel = getObjectById(selectedObjectId)
            if (sel && sel.type === "group") {
                for (var i = 0; i < objects.length; i++) {
                    if (objects[i] && objects[i].groupId === selectedObjectId) dirty.push(objects[i].id)
                }
            }
        }
        if (dirty.length > 0) {
            notifyObjectUpdated(dirty, false, false)
        }
    }

    function syncToSelectedObject(immediate) {
        if (isSyncing || !selectedObject) return
        var obj = selectedObject
        _syncObjectPositionsFromState(obj)

        var touchedIds = EditorFieldMap.syncToObject(root, obj, objects, selectedObjectId, selectedObjectIds, LockGradientUtils)
        if (touchedIds && touchedIds.length > 0) {
            for (var ti = 0; ti < touchedIds.length; ti++) {
                _pendingDirtyIds[touchedIds[ti]] = true
            }
        } else {
            _pendingDirtyIds[obj.id] = true
        }

        if (immediate === true) {
            commitObjectsNow()
        } else if (!commitObjectsTimer.running) {
            commitObjectsTimer.restart()
        }
    }

    function syncSinglePropToSelectedObject(propName, immediate) {
        if (isSyncing || !selectedObject || !propName) return
        var obj = selectedObject
        var touchedIds
        if (propName === "posX" || propName === "posY" || propName === "posX_ratio" || propName === "posY_ratio" || propName === "groupOffsetX" || propName === "groupOffsetY") {
            _syncObjectPositionsFromState(obj)
            touchedIds = [obj.id]
        } else {
            touchedIds = EditorFieldMap.syncSingleFieldToObject(root, obj, objects, selectedObjectId, selectedObjectIds, propName, LockGradientUtils)
            if (propName === "positionMode" || propName === "anchorX" || propName === "anchorY" || propName === "anchorOffsetX" || propName === "anchorOffsetY" || propName === "scaleMode" || propName === "responsiveScale") {
                if (!obj.groupId && screenWidth > 0 && screenHeight > 0) {
                    var topPos = LockGeometry.resolveTopLevelPos(obj, true, screenWidth, screenHeight, root, false)
                    obj.posX_ratio = Number((topPos.x / screenWidth).toFixed(4))
                    obj.posY_ratio = Number((topPos.y / screenHeight).toFixed(4))
                    _internalPosUpdating = true
                    _setStateProp("posX_ratio", obj.posX_ratio)
                    _setStateProp("posY_ratio", obj.posY_ratio)
                    _setStateProp("posX", Math.round(topPos.x))
                    _setStateProp("posY", Math.round(topPos.y))
                    _internalPosUpdating = false
                }
            }
        }
        if (touchedIds && touchedIds.length > 0) {
            for (var ti = 0; ti < touchedIds.length; ti++) {
                _pendingDirtyIds[touchedIds[ti]] = true
            }
        } else {
            _pendingDirtyIds[obj.id] = true
        }

        if (immediate === true) {
            commitObjectsNow()
        } else if (!commitObjectsTimer.running) {
            commitObjectsTimer.restart()
        }
    }

    function setPropertyExpression(propKey, exprStr) {
        if (!selectedObject || !propKey) return
        var exprs = expressions ? Object.assign({}, expressions) : ({})
        var clean = (exprStr !== undefined && exprStr !== null) ? exprStr.trim() : ""
        if (clean === "") {
            delete exprs[propKey]
        } else {
            exprs[propKey] = clean
        }
        expressions = exprs
        syncToSelectedObject(true)
        commitObjectsNow()
        LockAnimSlots.scanPreset(root.objects)
        LockEnv.scanPresetDemands(root.objects)
        pushHistorySnapshot(I18n.t("lockscreen.editor.actions.modify_expr", "Modify Expression"))
    }

    function getPropertyExpression(propKey) {
        if (!selectedObject || !propKey) return ""
        var exprs = expressions
        if (exprs && exprs[propKey]) {
            return exprs[propKey]
        }
        return ""
    }

    function setAlias(val) {
        if (!selectedObject) return
        var clean = (val !== undefined && val !== null) ? val.trim() : ""
        if (alias !== clean) {
            alias = clean
            syncToSelectedObject(true)
            commitObjectsNow()
            pushHistorySnapshot(I18n.t("lockscreen.editor.actions.modify_alias", "Modify Alias"))
        }
    }

    function setGroupState(key, val) {
        if (!selectedObject) return
        if (selectedObject.type !== "group") return
        if (!key || typeof key !== "string" || key.trim() === "") return
        var k = key.trim()
        var st = state ? Object.assign({}, state) : ({})
        if (val === undefined || val === null || val === "") {
            delete st[k]
        } else {
            var num = Number(val)
            st[k] = isNaN(num) ? 0 : num
        }
        state = st
        syncToSelectedObject(true)
        commitObjectsNow()
        pushHistorySnapshot(I18n.t("lockscreen.editor.actions.modify_state", "Modify State"))
    }

    function removeGroupStateKey(key) {
        setGroupState(key, undefined)
    }

    function setHitboxProperty(key, val) {
        if (!selectedObject || !key) return
        var hb = hitbox ? Object.assign({}, hitbox) : ({})
        if (val === undefined || val === null || val === "") {
            delete hb[key]
        } else {
            hb[key] = val
        }
        hitbox = hb
        syncToSelectedObject(true)
        commitObjectsNow()
        pushHistorySnapshot(I18n.t("lockscreen.editor.actions.modify_hitbox", "Modify Hitbox"))
    }

    function setAction(eventName, actionString) {
        if (!selectedObject || !eventName) return
        var acts = actions ? Object.assign({}, actions) : ({})
        var clean = (actionString !== undefined && actionString !== null) ? actionString.trim() : ""
        if (clean === "") {
            delete acts[eventName]
        } else {
            acts[eventName] = clean
        }
        actions = acts
        syncToSelectedObject(true)
        commitObjectsNow()
        pushHistorySnapshot(I18n.t("lockscreen.editor.actions.modify_action", "Modify Action"))
    }

    function getPropertyMotion(propKey) {
        if (!selectedObject || !propKey) return null
        return (motion && motion[propKey]) ? motion[propKey] : null
    }

    function setPropertyMotion(propKey, motionObj) {
        if (!selectedObject || !propKey) return
        var m = motion ? Object.assign({}, motion) : ({})
        if (!motionObj || Object.keys(motionObj).length === 0) {
            delete m[propKey]
        } else {
            m[propKey] = Object.assign({}, motionObj)
        }
        motion = m
        syncToSelectedObject(true)
        commitObjectsNow()
        pushHistorySnapshot(I18n.t("lockscreen.editor.actions.modify_motion", "Modify Motion"))
    }

    function _connectSyncedPropertyHandlers() {
        var props = EditorFieldMap.SYNC_WATCH_PROPS
        for (var i = 0; i < props.length; i++) {
            (function(pName) {
                var sig = root[pName + "Changed"]
                if (sig && typeof sig.connect === "function") {
                    sig.connect(function() {
                        root.syncSinglePropToSelectedObject(pName)
                    })
                }
            })(props[i])
        }
    }

    onBlurEnabledChanged: {
        if (blurEnabled && liquidGlassEnabled) {
            liquidGlassEnabled = false
        }
        syncSinglePropToSelectedObject("blurEnabled")
    }
    onLiquidGlassEnabledChanged: {
        if (liquidGlassEnabled && blurEnabled) {
            blurEnabled = false
        }
        syncSinglePropToSelectedObject("liquidGlassEnabled")
    }

    // Resolucción de Familias y Colores Semánticos
    readonly property string resolvedFontFamily: {
        if (useSystemFont && customFontFamily !== "") {
            return customFontFamily
        }
        if (fontChoice === 0) return Theme.fontFamilyDisplay || Theme.fontFamily
        if (fontChoice === 1) return Theme.fontFamily
        if (fontChoice === 2) return Theme.fontFamilyRounded || Theme.fontFamily
        if (fontChoice === 3) return "monospace"
        return customFontFamily !== "" ? customFontFamily : Theme.fontFamily
    }

    readonly property color resolvedTextColor: {
        if (isCustomColor) return Qt.hsva(customHue, customSat, customVal, 1.0)
        return ColorUtils.resolveColor(textColorChoice)
    }

    function setCustomFromHex(hexStr) {
        var hsv = ColorUtils.hexToHsv(hexStr)
        if (hsv) { customHex = hexStr.trim().charAt(0) === "#" ? hexStr.trim() : "#" + hexStr.trim(); customHue = hsv.h; customSat = hsv.s; customVal = hsv.v }
    }

    function updateHexFromHsv() {
        customHex = ColorUtils.hsvToHex(customHue, customSat, customVal)
    }

    function updateCustomHexFromHsv() {
        updateHexFromHsv()
    }

    readonly property color resolvedStrokeColor: {
        if (isCustomStrokeColor) return Qt.hsva(customStrokeHue, customStrokeSat, customStrokeVal, 1.0)
        return ColorUtils.resolveColor(strokeColorChoice)
    }

    function setCustomStrokeFromHex(hexStr) {
        var hsv = ColorUtils.hexToHsv(hexStr)
        if (hsv) { customStrokeHex = hexStr.trim().charAt(0) === "#" ? hexStr.trim() : "#" + hexStr.trim(); customStrokeHue = hsv.h; customStrokeSat = hsv.s; customStrokeVal = hsv.v }
    }

    function updateStrokeHexFromHsv() {
        customStrokeHex = ColorUtils.hsvToHex(customStrokeHue, customStrokeSat, customStrokeVal)
    }

    readonly property color resolvedShadowColor: {
        if (isCustomShadowColor) return Qt.hsva(customShadowHue, customShadowSat, customShadowVal, customShadowAlpha)
        return ColorUtils.resolveColorWithAlpha(shadowColorChoice, customShadowAlpha)
    }

    function setCustomShadowFromHex(hexStr) {
        var hsv = ColorUtils.hexToHsv(hexStr)
        if (hsv) { customShadowHex = hexStr.trim().charAt(0) === "#" ? hexStr.trim() : "#" + hexStr.trim(); customShadowHue = hsv.h; customShadowSat = hsv.s; customShadowVal = hsv.v }
    }

    function updateShadowHexFromHsv() {
        customShadowHex = ColorUtils.hsvToHex(customShadowHue, customShadowSat, customShadowVal)
    }

    // Configuración de Guías de Cámara y Snapping
    property bool showThirds: LockscreenConfig.showThirds
    property bool showCenter: LockscreenConfig.showCenter
    property bool showSafeZone: LockscreenConfig.showSafeZone
    property bool snapEnabled: LockscreenConfig.snapEnabled
    property real snapThreshold: LockscreenConfig.snapThreshold

    onShowThirdsChanged: {
        if (LockscreenConfig.showThirds !== showThirds) {
            LockscreenConfig.showThirds = showThirds
        }
    }
    onShowCenterChanged: {
        if (LockscreenConfig.showCenter !== showCenter) {
            LockscreenConfig.showCenter = showCenter
        }
    }
    onShowSafeZoneChanged: {
        if (LockscreenConfig.showSafeZone !== showSafeZone) {
            LockscreenConfig.showSafeZone = showSafeZone
        }
    }
    onSnapEnabledChanged: {
        if (LockscreenConfig.snapEnabled !== snapEnabled) {
            LockscreenConfig.snapEnabled = snapEnabled
        }
    }
    onSnapThresholdChanged: {
        if (LockscreenConfig.snapThreshold !== Math.round(snapThreshold)) {
            LockscreenConfig.snapThreshold = Math.round(snapThreshold)
        }
    }

    Connections {
        target: LockscreenConfig
        function onGuidelinesVisibleChanged() {
            if (root.guidelinesVisible !== LockscreenConfig.guidelinesVisible) {
                root.guidelinesVisible = LockscreenConfig.guidelinesVisible
            }
        }
        function onShowThirdsChanged() {
            if (root.showThirds !== LockscreenConfig.showThirds) {
                root.showThirds = LockscreenConfig.showThirds
            }
        }
        function onShowCenterChanged() {
            if (root.showCenter !== LockscreenConfig.showCenter) {
                root.showCenter = LockscreenConfig.showCenter
            }
        }
        function onShowSafeZoneChanged() {
            if (root.showSafeZone !== LockscreenConfig.showSafeZone) {
                root.showSafeZone = LockscreenConfig.showSafeZone
            }
        }
        function onSnapEnabledChanged() {
            if (root.snapEnabled !== LockscreenConfig.snapEnabled) {
                root.snapEnabled = LockscreenConfig.snapEnabled
            }
        }
        function onSnapThresholdChanged() {
            if (root.snapThreshold !== LockscreenConfig.snapThreshold) {
                root.snapThreshold = LockscreenConfig.snapThreshold
            }
        }
    }

    property bool snappedCenterX: false
    property bool snappedCenterY: false
    property bool snappedThirdLeft: false
    property bool snappedThirdRight: false
    property bool snappedThirdTop: false
    property bool snappedThirdBottom: false

    property var activeSmartGuides: []
    property var dragSpacingInfo: []
    property var altMeasureInfo: null
    property bool altPressed: false

    function computeAltMeasure(hoveredObjId, sW, sH) {
        if (!altPressed || !selectedObjectId || selectedObjectId === hoveredObjId) {
            altMeasureInfo = null
            return
        }
        var sel = selectedObject
        var hov = getObjectById(hoveredObjId)
        if (!sel || !hov || sel.type === "wallpaper_mask" || hov.type === "wallpaper_mask") {
            altMeasureInfo = null
            return
        }

        var sWidth = (sW && sW > 0) ? sW : (screenWidth > 0 ? screenWidth : 1920)
        var sHeight = (sH && sH > 0) ? sH : (screenHeight > 0 ? screenHeight : 1080)

        var selPos = LockGeometry.getObjectWorldPos(sel, sWidth, sHeight, root, false)
        var selCx = selPos.x
        var selCy = selPos.y
        var selMon = (selPos.monScale !== undefined) ? selPos.monScale : 1.0
        var selW = sel.type === "group"
            ? (sel.groupWidth || 200) * (sel.scaleX || 1.0) * (sel.uniformScale || 1.0) * selPos.scaleX * selMon
            : Math.max(30 * selMon, (sel.activeContentWidth > 0 ? sel.activeContentWidth : (sel.baseWidth || 320)) * (sel.scaleX || 1.0) * (sel.uniformScale || 1.0) * selPos.scaleX * selMon)
        var selH = sel.type === "group"
            ? (sel.groupHeight || 200) * (sel.scaleY || 1.0) * (sel.uniformScale || 1.0) * selPos.scaleY * selMon
            : Math.max(30 * selMon, (sel.activeContentHeight > 0 ? sel.activeContentHeight : (sel.baseHeight || 130)) * (sel.scaleY || 1.0) * (sel.uniformScale || 1.0) * selPos.scaleY * selMon)

        var hovPos = LockGeometry.getObjectWorldPos(hov, sWidth, sHeight, root, false)
        var hovCx = hovPos.x
        var hovCy = hovPos.y
        var hovMon = (hovPos.monScale !== undefined) ? hovPos.monScale : 1.0
        var hovW = hov.type === "group"
            ? (hov.groupWidth || 200) * (hov.scaleX || 1.0) * (hov.uniformScale || 1.0) * hovPos.scaleX * hovMon
            : Math.max(30 * hovMon, (hov.activeContentWidth > 0 ? hov.activeContentWidth : (hov.baseWidth || 320)) * (hov.scaleX || 1.0) * (hov.uniformScale || 1.0) * hovPos.scaleX * hovMon)
        var hovH = hov.type === "group"
            ? (hov.groupHeight || 200) * (hov.scaleY || 1.0) * (hov.uniformScale || 1.0) * hovPos.scaleY * hovMon
            : Math.max(30 * hovMon, (hov.activeContentHeight > 0 ? hov.activeContentHeight : (hov.baseHeight || 130)) * (hov.scaleY || 1.0) * (hov.uniformScale || 1.0) * hovPos.scaleY * hovMon)

        var selL = selCx - selW / 2, selR = selCx + selW / 2
        var selT = selCy - selH / 2, selB = selCy + selH / 2

        var hovL = hovCx - hovW / 2, hovR = hovCx + hovW / 2
        var hovT = hovCy - hovH / 2, hovB = hovCy + hovH / 2

        var res = { hasDistX: false, hasDistY: false }

        if (hovL >= selR) {
            res.hasDistX = true
            res.distX_start = selR
            res.distX_len = hovL - selR
            res.distX_y = (selT + selB) / 2
        } else if (selL >= hovR) {
            res.hasDistX = true
            res.distX_start = hovR
            res.distX_len = selL - hovR
            res.distX_y = (selT + selB) / 2
        }

        if (hovT >= selB) {
            res.hasDistY = true
            res.distY_start = selB
            res.distY_len = hovT - selB
            res.distY_x = (selL + selR) / 2
        } else if (selT >= hovB) {
            res.hasDistY = true
            res.distY_start = hovB
            res.distY_len = selT - hovB
            res.distY_x = (selL + selR) / 2
        }

        altMeasureInfo = res
    }

    function clearAltMeasure() {
        altMeasureInfo = null
    }

    // Estado de la Interfaz del Editor (HUD)
    property bool hudVisible: true
    property bool hintBarVisible: true
    property bool passwordTestingActive: false
    property bool panelVisible: true
    property bool layersPanelVisible: true
    property bool guidelinesVisible: LockscreenConfig.guidelinesVisible
    onGuidelinesVisibleChanged: {
        if (LockscreenConfig.guidelinesVisible !== guidelinesVisible) {
            LockscreenConfig.guidelinesVisible = guidelinesVisible
        }
    }
    property bool parallaxPreviewEnabled: true
    property int activeTab: 0
    property int activeObjectTab: 0 // 0: Diseño, 1: Efectos, 2: Dinámico
    property string inspectorUtilityMode: "presets" // "" | "presets" | "simulator" | "canvas"
    property bool addWidgetPopoverOpen: false
    property bool shortcutsModalOpen: false
    property bool fxBuilderOpen: false
    property string fxBuilderPropertyKey: ""
    property string fxBuilderLabel: ""
    property string fxBuilderKind: "number"

    function openFxBuilder(propKey, label, kind) {
        if (!propKey) return
        shortcutsModalOpen = false
        addWidgetPopoverOpen = false
        fxBuilderPropertyKey = propKey
        fxBuilderLabel = label || propKey
        fxBuilderKind = kind || "number"
        fxBuilderOpen = true
    }

    function closeFxBuilder() {
        fxBuilderOpen = false
    }

    onSelectedObjectIdChanged: {
        if (selectedObjectId !== "") {
            inspectorUtilityMode = ""
        } else if (inspectorUtilityMode === "") {
            inspectorUtilityMode = "presets"
        }
        if (fxBuilderOpen) {
            closeFxBuilder()
        }
    }

    property bool isInteracting: false
    property string activeInteractionType: ""
    property bool shiftPressed: false
    property bool ctrlPressed: false
    property bool spacePressed: false

    // Zoom y Pan del Canvas
    property real canvasZoom: 1.0
    property real canvasPanX: 0.0
    property real canvasPanY: 0.0

    function applyZoomAt(mouseX, mouseY, factor, screenW, screenH) {
        var sw = (typeof screenW === "number" && !isNaN(screenW) && screenW > 0) ? screenW : (activeScreen ? activeScreen.width : 1920)
        var sh = (typeof screenH === "number" && !isNaN(screenH) && screenH > 0) ? screenH : (activeScreen ? activeScreen.height : 1080)
        var mx = (typeof mouseX === "number" && !isNaN(mouseX)) ? mouseX : sw / 2
        var my = (typeof mouseY === "number" && !isNaN(mouseY)) ? mouseY : sh / 2

        var oldZoom = (typeof canvasZoom === "number" && !isNaN(canvasZoom) && canvasZoom > 0) ? canvasZoom : 1.0
        var newZoom = Math.max(0.20, Math.min(5.0, Number((oldZoom * factor).toFixed(2))))
        if (Math.abs(newZoom - oldZoom) < 0.001) return

        var panX = (typeof canvasPanX === "number" && !isNaN(canvasPanX)) ? canvasPanX : 0.0
        var panY = (typeof canvasPanY === "number" && !isNaN(canvasPanY)) ? canvasPanY : 0.0

        var cx = (mx - panX) / oldZoom
        var cy = (my - panY) / oldZoom

        canvasZoom = newZoom
        canvasPanX = Number((mx - cx * newZoom).toFixed(1))
        canvasPanY = Number((my - cy * newZoom).toFixed(1))
    }

    function setZoomLevel(targetZoom, screenW, screenH) {
        if (typeof targetZoom !== "number" || isNaN(targetZoom) || targetZoom <= 0) return
        var sw = (typeof screenW === "number" && !isNaN(screenW) && screenW > 0) ? screenW : (activeScreen ? activeScreen.width : 1920)
        var sh = (typeof screenH === "number" && !isNaN(screenH) && screenH > 0) ? screenH : (activeScreen ? activeScreen.height : 1080)
        if (Math.abs(targetZoom - 1.0) < 0.001) {
            resetZoom()
            return
        }
        var old = (typeof canvasZoom === "number" && !isNaN(canvasZoom) && canvasZoom > 0) ? canvasZoom : 1.0
        var factor = targetZoom / old
        applyZoomAt(sw / 2, sh / 2, factor, sw, sh)
    }

    function zoomIn(screenW, screenH) {
        var sw = screenW || (activeScreen ? activeScreen.width : 1920)
        var sh = screenH || (activeScreen ? activeScreen.height : 1080)
        applyZoomAt(sw / 2, sh / 2, 1.15, sw, sh)
    }

    function zoomOut(screenW, screenH) {
        var sw = screenW || (activeScreen ? activeScreen.width : 1920)
        var sh = screenH || (activeScreen ? activeScreen.height : 1080)
        applyZoomAt(sw / 2, sh / 2, 1.0 / 1.15, sw, sh)
    }

    function resetZoom() {
        canvasZoom = 1.0
        canvasPanX = 0.0
        canvasPanY = 0.0
    }

    function zoomToFit(screenW, screenH) {
        resetZoom()
    }

    function panBy(dx, dy) {
        if (typeof dx === "number" && !isNaN(dx)) canvasPanX = Number((canvasPanX + dx).toFixed(1))
        if (typeof dy === "number" && !isNaN(dy)) canvasPanY = Number((canvasPanY + dy).toFixed(1))
    }

    // Feedback y Notificaciones
    property bool saveFeedback: false
    property string saveMsg: I18n.t("lockscreen.editor.presets_ui.toast_preset_saved", "Preset saved!")
    Timer {
        id: feedbackTimer
        interval: 2200
        onTriggered: root.saveFeedback = false
    }

    // GESTIÓN DE PRESETS — delegado a PresetManager
    PresetManager {
        id: presetManager
        editorState: root
    }

    // Thin wrappers (mantiene API pública hacia InspectorPanel)
    signal thumbnailCaptureRequested(string presetName, string destPath)
    readonly property alias thumbsDir: presetManager.thumbsDir
    readonly property alias thumbnailRevision: presetManager.thumbnailRevision
    readonly property alias availableThumbs: presetManager.availableThumbs
    readonly property alias hasRecoverableAutosave: presetManager.hasRecoverableAutosave
    readonly property alias recoverablePresetName: presetManager.recoverablePresetName

    function notifyThumbnailSaved(pName)       { presetManager.markThumbnailReady(pName) }
    function refreshPresetsList()              { presetManager.refreshPresetsList() }
    function serializeState(n)                 { return presetManager.serializeState(n) }
    function applyJsonObject(obj)              { presetManager.applyJsonObject(obj) }
    function loadPreset(name)                  { presetManager.loadPreset(name) }
    function applyPresetAsActive(name)         { presetManager.applyPresetAsActive(name) }
    function saveCurrentPreset(name)           { presetManager.saveCurrentPreset(name) }
    function saveCurrentPresetAndSwitch(kind, target) { presetManager.saveCurrentPreset("", kind, target) }
    function savePresetAs(newName)             { presetManager.savePresetAs(newName) }
    function createNewPresetFromDefault(name, tpl)  { presetManager.createNewPresetFromDefault(name, tpl) }
    function cloneBuiltinPreset(tpl)               { presetManager.cloneBuiltinPreset(tpl) }
    function deletePreset(name)                { presetManager.deletePreset(name) }
    function importPresetFromFile()            { presetManager.importPresetFromFile() }
    function exportActivePreset()              { presetManager.exportActivePreset() }
    function restoreAutosave()                 { presetManager.restoreAutosave() }
    function discardAutosave()                 { presetManager.discardAutosave() }
    // Alineaciones Rápidas
    function _visualBoundingSize() {
        var curObj = selectedObject
        var pGrp = (curObj && curObj.groupId) ? getObjectById(curObj.groupId) : null
        var monScale = LockGeometry.getEffectiveMonitorScale(curObj, pGrp, screenWidth, screenHeight, root)
        var grpPos = pGrp ? LockGeometry.getGroupWorldPos(pGrp, screenWidth, screenHeight, root, false) : null
        var gSx = grpPos ? grpPos.scaleX : 1.0
        var gSy = grpPos ? grpPos.scaleY : 1.0
        var effBaseW = (curObj && curObj.type === "group") ? (groupWidth || baseWidth) : (activeContentWidth > 0 ? activeContentWidth : baseWidth)
        var effBaseH = (curObj && curObj.type === "group") ? (groupHeight || baseHeight) : (activeContentHeight > 0 ? activeContentHeight : baseHeight)
        return {
            w: effBaseW * (scaleX ?? 1.0) * (uniformScale ?? 1.0) * gSx * monScale,
            h: effBaseH * (scaleY ?? 1.0) * (uniformScale ?? 1.0) * gSy * monScale
        }
    }

    function _alignVisualHelper(targetCenterX, targetCenterY) {
        var sz = _visualBoundingSize()
        var anchor = LockGeometry.visualCenterToAnchor(targetCenterX, targetCenterY, pivotX ?? 0.5, pivotY ?? 0.5, sz.w, sz.h, rotation ?? 0.0)
        posX = Math.round(anchor.x)
        posY = Math.round(anchor.y)
    }

    function alignTopLeft() {
        var sz = _visualBoundingSize()
        _alignVisualHelper(sz.w / 2 + screenWidth * 0.06, sz.h / 2 + screenHeight * 0.08)
    }
    function alignTopCenter() {
        var sz = _visualBoundingSize()
        _alignVisualHelper(screenWidth / 2, sz.h / 2 + screenHeight * 0.08)
    }
    function alignTopRight() {
        var sz = _visualBoundingSize()
        _alignVisualHelper(screenWidth - (sz.w / 2 + screenWidth * 0.06), sz.h / 2 + screenHeight * 0.08)
    }
    function alignCenterLeft() {
        var sz = _visualBoundingSize()
        _alignVisualHelper(sz.w / 2 + screenWidth * 0.06, screenHeight / 2)
    }
    function alignCenter() {
        _alignVisualHelper(screenWidth / 2, screenHeight / 2)
    }
    function alignCenterRight() {
        var sz = _visualBoundingSize()
        _alignVisualHelper(screenWidth - (sz.w / 2 + screenWidth * 0.06), screenHeight / 2)
    }
    function alignBottomLeft() {
        var sz = _visualBoundingSize()
        _alignVisualHelper(sz.w / 2 + screenWidth * 0.06, screenHeight - (sz.h / 2 + screenHeight * 0.10))
    }
    function alignBottomCenter() {
        var sz = _visualBoundingSize()
        _alignVisualHelper(screenWidth / 2, screenHeight - (sz.h / 2 + screenHeight * 0.10))
    }
    function alignBottomRight() {
        var sz = _visualBoundingSize()
        _alignVisualHelper(screenWidth - (sz.w / 2 + screenWidth * 0.06), screenHeight - (sz.h / 2 + screenHeight * 0.10))
    }

    function resetTransform() {
        posX = Math.round(screenWidth / 2)
        posY = Math.round(screenHeight * 0.38)
        scaleX = 1.0
        scaleY = 1.0
        uniformScale = 1.0
        rotation = 0.0
        pivotX = 0.5
        pivotY = 0.5
        perspectiveX = 0.0
        perspectiveY = 0.0
        perspectiveDistance = 800.0
        elementOpacity = 1.0
        syncToSelectedObject(true)
        commitAction(I18n.t("lockscreen.editor.actions.reset_transform", "Reset Transform"))
    }

    function alignSelectedObjects(mode) {
        var targets = (selectedObjectIds && selectedObjectIds.length > 0)
            ? selectedObjectIds.slice()
            : (selectedObjectId ? [selectedObjectId] : [])
        if (targets.length === 0) return

        var sW = (screenWidth > 0) ? screenWidth : 1920
        var sH = (screenHeight > 0) ? screenHeight : 1080
        var targetObjs = []
        var groupMap = {}
        for (var i = 0; i < objects.length; i++) {
            var o = objects[i]
            if (targets.indexOf(o.id) !== -1 && o.type !== "wallpaper_mask") targetObjs.push(o)
            if (o.type === "group") groupMap[o.id] = o
        }
        if (targetObjs.length === 0) return

        var newPositions = TransformAndAlignOps.computeAlignment(targetObjs, groupMap, mode, sW, sH, LockGeometry, root)
        var touchedIds = []
        var affectedGroups = {}
        for (var k = 0; k < objects.length; k++) {
            var item = objects[k]
            if (newPositions[item.id]) {
                var pos = newPositions[item.id]
                item.posX_ratio = Number((pos.x / sW).toFixed(4))
                item.posY_ratio = Number((pos.y / sH).toFixed(4))
                if (item.groupId) {
                    affectedGroups[item.groupId] = true
                    var pGrp = groupMap[item.groupId]
                    var pPos = pGrp ? LockGeometry.getGroupWorldPos(pGrp, sW, sH, root, false) : { x: 0.5 * sW, y: 0.5 * sH, rot: 0, scaleX: 1, scaleY: 1, monScale: 1 }
                    var diffX = pos.x - pPos.x
                    var diffY = pos.y - pPos.y
                    var pRad = (pPos.rot || 0) * (Math.PI / 180.0)
                    var unrotX = diffX * Math.cos(pRad) + diffY * Math.sin(pRad)
                    var unrotY = -diffX * Math.sin(pRad) + diffY * Math.cos(pRad)
                    var safeDivX = Math.max(0.01, (pPos.scaleX || 1) * (pPos.monScale || 1))
                    var safeDivY = Math.max(0.01, (pPos.scaleY || 1) * (pPos.monScale || 1))
                    item.groupOffsetX = Math.round(unrotX / safeDivX)
                    item.groupOffsetY = Math.round(unrotY / safeDivY)
                } else if (item.positionMode === "anchor") {
                    var monSc = Math.max(0.01, LockGeometry.getEffectiveMonitorScale(item, null, sW, sH, root))
                    item.anchorOffsetX = Number(((pos.x - (item.anchorX ?? 0.5) * sW) / monSc).toFixed(1))
                    item.anchorOffsetY = Number(((pos.y - (item.anchorY ?? 0.5) * sH) / monSc).toFixed(1))
                }
                touchedIds.push(item.id)
            }
        }
        for (var gid in affectedGroups) {
            recalculateGroupBounds(gid)
            touchedIds.push(gid)
        }
        notifyObjectUpdated(touchedIds, false, true)
        syncFromSelectedObject()
        commitAction(I18n.t("lockscreen.editor.actions.align_objects", "Align Objects"))
    }

    function nudgeSelectedObjects(deltaPxX, deltaPxY, sW, sH) {
        if (!selectedObjectId && (!selectedObjectIds || selectedObjectIds.length === 0)) return
        var sWidth = (sW && sW > 0) ? sW : (screenWidth > 0 ? screenWidth : 1920)
        var sHeight = (sH && sH > 0) ? sH : (screenHeight > 0 ? screenHeight : 1080)

        var targetIds = (selectedObjectIds && selectedObjectIds.length > 0) ? selectedObjectIds : [selectedObjectId]
        var touchedIds = []
        var affectedGroups = {}

        for (var k = 0; k < objects.length; k++) {
            var item = objects[k]
            if (targetIds.indexOf(item.id) !== -1) {
                if (item.locked || item.type === "wallpaper_mask") continue
                if (item.groupId) {
                    affectedGroups[item.groupId] = true
                    var pGrpN = getObjectById(item.groupId)
                    var grpMon = Math.max(0.01, LockGeometry.getEffectiveMonitorScale(item, pGrpN, sWidth, sHeight, root))
                    item.groupOffsetX = Math.round((item.groupOffsetX || 0) + deltaPxX / grpMon)
                    item.groupOffsetY = Math.round((item.groupOffsetY || 0) + deltaPxY / grpMon)
                } else if (item.positionMode === "anchor") {
                    var topMon = Math.max(0.01, LockGeometry.getEffectiveMonitorScale(item, null, sWidth, sHeight, root))
                    item.anchorOffsetX = Number(((item.anchorOffsetX ?? 0) + deltaPxX / topMon).toFixed(1))
                    item.anchorOffsetY = Number(((item.anchorOffsetY ?? 0) + deltaPxY / topMon).toFixed(1))
                    var nextAncPos = LockGeometry.resolveTopLevelPos(item, false, sWidth, sHeight, root, false)
                    item.posX_ratio = Number((nextAncPos.x / sWidth).toFixed(4))
                    item.posY_ratio = Number((nextAncPos.y / sHeight).toFixed(4))
                } else {
                    var curX = (item.posX_ratio ?? 0.5) * sWidth
                    var curY = (item.posY_ratio ?? 0.5) * sHeight
                    var nextX = curX + deltaPxX
                    var nextY = curY + deltaPxY
                    item.posX_ratio = Number((nextX / sWidth).toFixed(4))
                    item.posY_ratio = Number((nextY / sHeight).toFixed(4))
                }
                touchedIds.push(item.id)
            }
        }
        for (var gid in affectedGroups) {
            recalculateGroupBounds(gid)
            touchedIds.push(gid)
        }
        notifyObjectUpdated(touchedIds, false, true)
        syncFromSelectedObject()
        commitAction(I18n.t("lockscreen.editor.actions.nudge_objects", "Nudge Objects"))
    }

    // Helper para actualizar propiedades en objeto (y grupo hijo si aplica) sin mutar snapshots en sitio
    function _applyGroupAwareMetaPatch(id, patchMap, actionLabel) {
        var nextObjs = objects.slice()
        var touched = []
        var foundIdx = -1
        for (var i = 0; i < nextObjs.length; i++) {
            if (nextObjs[i] && nextObjs[i].id === id) {
                foundIdx = i
                break
            }
        }
        if (foundIdx === -1) return

        var updatedMain = cloneObj(nextObjs[foundIdx])
        for (var pk in patchMap) {
            updatedMain[pk] = patchMap[pk]
        }
        nextObjs[foundIdx] = updatedMain
        touched.push(id)

        if (updatedMain.type === "group") {
            for (var j = 0; j < nextObjs.length; j++) {
                if (nextObjs[j] && nextObjs[j].groupId === id) {
                    var updatedChild = cloneObj(nextObjs[j])
                    for (var pkc in patchMap) {
                        updatedChild[pkc] = patchMap[pkc]
                    }
                    nextObjs[j] = updatedChild
                    touched.push(updatedChild.id)
                }
            }
        }

        objects = nextObjs
        if (selectedObjectId === id) {
            var prevSync = isSyncing
            isSyncing = true
            for (var pks in patchMap) {
                if (root[pks] !== undefined && root[pks] !== patchMap[pks]) {
                    root[pks] = patchMap[pks]
                }
            }
            isSyncing = prevSync
        }
        notifyObjectUpdated(touched, true, true)
        commitAction(actionLabel)
    }

    function _applyGroupAwareMetaField(id, fieldName, fieldVal, actionLabel) {
        var patch = {}
        patch[fieldName] = fieldVal
        _applyGroupAwareMetaPatch(id, patch, actionLabel)
    }

    // Manipulación de Pantallas y Foco
    function _resolveScreenDesc(tScreen) {
        if (!tScreen || tScreen === "all" || tScreen === "primary" || tScreen === "secondary" || tScreen === "portrait" || tScreen === "landscape") return ""
        var scrs = Quickshell.screens ?? []
        for (var i = 0; i < scrs.length; i++) {
            if (scrs[i] && scrs[i].name === tScreen) {
                return scrs[i].description || scrs[i].model || ""
            }
        }
        return ""
    }

    function setObjectTargetScreen(id, tScreen) {
        var desc = _resolveScreenDesc(tScreen)
        _applyGroupAwareMetaPatch(id, { targetScreen: tScreen, targetScreenDesc: desc }, I18n.t("lockscreen.editor.actions.change_screen", "Change Target Screen"))
    }

    function setObjectFocusMode(id, fMode) {
        _applyGroupAwareMetaField(id, "focusMode", fMode, I18n.t("lockscreen.editor.actions.change_focus_mode", "Change Focus Mode"))
    }

    function setObjectResponsiveScale(id, resp) {
        _applyGroupAwareMetaField(id, "responsiveScale", resp, I18n.t("lockscreen.editor.actions.toggle_responsive", "Toggle Responsive Scale"))
        if (selectedObjectId === id) _syncEditorPosForViewportChange()
    }

    function setObjectScaleMode(id, mode) {
        var validMode = (mode === "height" || mode === "width" || mode === "none") ? mode : "fitMin"
        _applyGroupAwareMetaField(id, "scaleMode", validMode, I18n.t("lockscreen.editor.actions.change_scale_mode", "Change Scale Mode"))
        if (selectedObjectId === id) _syncEditorPosForViewportChange()
    }

    function setObjectPositionMode(id, mode) {
        var ids = id ? [id] : ((selectedObjectIds && selectedObjectIds.length > 0) ? selectedObjectIds : (selectedObjectId ? [selectedObjectId] : []))
        if (ids.length === 0) return
        var nextMode = (mode === "anchor") ? "anchor" : "ratio"
        var sW = screenWidth > 0 ? screenWidth : 1920
        var sH = screenHeight > 0 ? screenHeight : 1080
        var nextObjs = objects.slice()
        var touchedIds = []
        for (var t = 0; t < ids.length; t++) {
            var targetId = ids[t]
            var obj = getObjectById(targetId)
            if (!obj || obj.groupId) continue
            if ((obj.positionMode ?? "ratio") === nextMode) continue
            var curPos = LockGeometry.resolveTopLevelPos(obj, selectedObjectId === targetId, sW, sH, root, false)
            for (var i = 0; i < nextObjs.length; i++) {
                if (nextObjs[i] && nextObjs[i].id === targetId) {
                    var upd = cloneObj(nextObjs[i])
                    upd.positionMode = nextMode
                    if (nextMode === "anchor") {
                        var ax = curPos.x / sW < 0.33 ? 0.0 : (curPos.x / sW > 0.67 ? 1.0 : 0.5)
                        var ay = curPos.y / sH < 0.33 ? 0.0 : (curPos.y / sH > 0.67 ? 1.0 : 0.5)
                        var off = LockGeometry.computeAnchorOffsetsFromPos(curPos.x, curPos.y, ax, ay, sW, sH, curPos.monScale)
                        upd.anchorX = ax
                        upd.anchorY = ay
                        upd.anchorOffsetX = off.x
                        upd.anchorOffsetY = off.y
                    } else {
                        upd.posX_ratio = Number((curPos.x / sW).toFixed(4))
                        upd.posY_ratio = Number((curPos.y / sH).toFixed(4))
                    }
                    nextObjs[i] = upd
                    touchedIds.push(targetId)
                    break
                }
            }
        }
        if (touchedIds.length === 0) return
        objects = nextObjs
        syncFromSelectedObject()
        notifyObjectUpdated(touchedIds, true, true)
        commitAction(I18n.t("lockscreen.editor.actions.change_pos_mode", "Change Position Mode"))
    }

    function setObjectAnchorPoint(id, ax, ay, keepVisualPos) {
        var ids = id ? [id] : ((selectedObjectIds && selectedObjectIds.length > 0) ? selectedObjectIds : (selectedObjectId ? [selectedObjectId] : []))
        if (ids.length === 0) return
        var sW = screenWidth > 0 ? screenWidth : 1920
        var sH = screenHeight > 0 ? screenHeight : 1080
        var nAx = Number(Math.max(0.0, Math.min(1.0, Number(ax))).toFixed(3))
        var nAy = Number(Math.max(0.0, Math.min(1.0, Number(ay))).toFixed(3))
        var keepVis = (keepVisualPos !== false)
        var nextObjs = objects.slice()
        var touchedIds = []
        for (var t = 0; t < ids.length; t++) {
            var targetId = ids[t]
            var obj = getObjectById(targetId)
            if (!obj || obj.groupId) continue
            var curPos = LockGeometry.resolveTopLevelPos(obj, selectedObjectId === targetId, sW, sH, root, false)
            for (var i = 0; i < nextObjs.length; i++) {
                if (nextObjs[i] && nextObjs[i].id === targetId) {
                    var upd = cloneObj(nextObjs[i])
                    upd.positionMode = "anchor"
                    upd.anchorX = nAx
                    upd.anchorY = nAy
                    if (keepVis) {
                        var off = LockGeometry.computeAnchorOffsetsFromPos(curPos.x, curPos.y, nAx, nAy, sW, sH, curPos.monScale)
                        upd.anchorOffsetX = off.x
                        upd.anchorOffsetY = off.y
                    } else {
                        var resolved = LockGeometry.resolveTopLevelPos(upd, false, sW, sH, root, false)
                        upd.posX_ratio = Number((resolved.x / sW).toFixed(4))
                        upd.posY_ratio = Number((resolved.y / sH).toFixed(4))
                    }
                    nextObjs[i] = upd
                    touchedIds.push(targetId)
                    break
                }
            }
        }
        if (touchedIds.length === 0) return
        objects = nextObjs
        syncFromSelectedObject()
        notifyObjectUpdated(touchedIds, true, true)
        commitAction(I18n.t("lockscreen.editor.actions.change_anchor", "Change Screen Anchor"))
    }

    function moveObjectToScreen(id, targetMon) {
        setObjectTargetScreen(id, targetMon)
    }

    function duplicateObjectToScreen(id, targetMon) {
        commitObjectsNow()
        var src = null
        for (var i = 0; i < objects.length; i++) {
            if (objects[i] && objects[i].id === id) { src = objects[i]; break }
        }
        if (!src) return
        var baseTs = Date.now()
        var clone = JSON.parse(JSON.stringify(src))
        clone.id = src.type + "_" + baseTs + "_" + (++root._dupUidSeq)
        var monLabel = targetMon === "all" ? I18n.t("lockscreen.editor.hud.all", "All") : targetMon
        clone.name = src.name + " (" + monLabel + ")"
        clone.targetScreen = targetMon
        clone.targetScreenDesc = _resolveScreenDesc(targetMon)
        var nextZ = objects.length + 1
        clone.zIndex = nextZ++
        var newArr = objects.slice()
        newArr.push(clone)

        if (src.type === "group") {
            var idMap = {}
            idMap[src.id] = clone.id
            var clonedTree = [clone]
            var cloneQueue = [src.id]
            while (cloneQueue.length > 0) {
                var parentOldId = cloneQueue.shift()
                var parentNewId = idMap[parentOldId]
                for (var c = 0; c < objects.length; c++) {
                    var child = objects[c]
                    if (child && child.groupId === parentOldId) {
                        var childClone = JSON.parse(JSON.stringify(child))
                        childClone.id = child.type + "_" + baseTs + "_" + (++root._dupUidSeq)
                        childClone.groupId = parentNewId
                        childClone.targetScreen = targetMon
                        childClone.targetScreenDesc = clone.targetScreenDesc
                        childClone.zIndex = nextZ++
                        idMap[child.id] = childClone.id
                        newArr.push(childClone)
                        clonedTree.push(childClone)
                        if (child.type === "group") {
                            cloneQueue.push(child.id)
                        }
                    }
                }
            }
            for (var r = 0; r < clonedTree.length; r++) {
                var co = clonedTree[r]
                if (co.type === "group" && co.childrenIds) {
                    co.childrenIds = co.childrenIds.map(function(cid) { return idMap[cid] || cid })
                }
                if (co.maskTargetId && idMap[co.maskTargetId]) co.maskTargetId = idMap[co.maskTargetId]
                if (co.maskTargetIds) co.maskTargetIds = co.maskTargetIds.map(function(tid) { return idMap[tid] || tid })
                if (co.templateGroupId && idMap[co.templateGroupId]) co.templateGroupId = idMap[co.templateGroupId]
                if (co.glyphGroupId && idMap[co.glyphGroupId]) co.glyphGroupId = idMap[co.glyphGroupId]
                if (co.passwordInputId && idMap[co.passwordInputId]) co.passwordInputId = idMap[co.passwordInputId]
            }
        }

        objects = newArr
        selectedObjectId = clone.id
        selectedObjectIds = [clone.id]
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction(I18n.t("lockscreen.editor.actions.duplicate_to_screen", "Duplicate to Screen"))
    }

    // Carga Inicial al Completar el Componente
    Component.onCompleted: {
        if (root.initialPresetOverride !== "") {
            if (!root.objects || root.objects.length === 0) {
                root.activePresetName = root.initialPresetOverride
                loadPreset(root.initialPresetOverride)
            }
        } else {
            var txt = ""
            try {
                txt = lockscreenConfFile.text()
            } catch(e) {
                console.warn("[EditorState] Error leyendo lockscreenConfFile:", e)
            }
            var confAct = ""
            if (txt && txt.trim() !== "") {
                var m = txt.match(/^activePreset\s*=\s*([^\r\n#]+)/m)
                if (m && m[1]) confAct = m[1].trim().replace(/^['"]|['"]$/g, "")
            }
            var initial = confAct || LockscreenConfig.activePreset || ""
            if (initial !== "") {
                if (root.activePresetName !== initial || !root.objects || root.objects.length === 0) {
                    root.activePresetName = initial
                    loadPreset(initial)
                }
            } else if (!root.objects || root.objects.length === 0) {
                var fallbackAct = (typeof LockscreenConfig !== "undefined" && LockscreenConfig.activePreset) ? LockscreenConfig.activePreset : "default"
                root.activePresetName = fallbackAct
                loadPreset(fallbackAct)
            }
        }
        refreshPresetsList()
        root.selectedObjectId = ""
        root.selectedObjectIds = []
        root.syncFromSelectedObject()
        root._connectSyncedPropertyHandlers()
        LockEnv.activeStateRef = root
        if (root.objects && root.objects.length > 0) {
            LockEnv.scanPresetDemands(root.objects)
        }
    }

    Component.onDestruction: {
        if (LockEnv.activeStateRef === root) {
            LockEnv.activeStateRef = null
        }
    }
}
