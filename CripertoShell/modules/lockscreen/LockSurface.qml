import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import CripertoShell 1.0
import "."
import "widgets"
import "LockGeometry.js" as LockGeometry

Item {
    id: root
    focus: true
    Keys.enabled: true
    Keys.priority: Keys.BeforeItem

    required property var screen
    required property var context
    onContextChanged: {
        if (root.context && typeof LockExpressionEngine !== "undefined") {
            LockExpressionEngine.lockContext = root.context
        }
    }
    property string targetScreenName: ""
    property var windowRef: null
    property var editorState: null
    property bool isEditMode: false
    property bool isTestMode: false
    property bool closeWithSignalOnly: false
    signal testCloseRequested()
    property bool _elementsReady: false
    property bool _unlocking: false
    property bool _unlockResumeSent: false
    readonly property bool _xrayActive: (typeof HyprlandConfig !== "undefined" && !!HyprlandConfig.sessionLockXray)
    readonly property bool _canAnimateSurface: !root.isEditMode && LockEnv.animationsAllowed && !GamemodeService.gamemodeActive && (root.isTestMode || root._xrayActive)
    readonly property bool isWallpaperBlurred: (typeof LockscreenConfig !== "undefined" && LockscreenConfig.blurWallpaper)
    readonly property bool isWallpaperVideo: WallpaperConfig.isVideoFile(root.monitorWallpaperPath)
    readonly property bool isWallpaperVideoLive: root.isWallpaperVideo
        && WallpaperConfig.videoEnabled
        && LockscreenConfig.lockscreenVideoMode === "live"
        && !root.isWallpaperBlurred
        && (!root.isEditMode || root.isActiveEditorScreen)
    readonly property bool isDepthCutoutSuppressed: root.isWallpaperBlurred || root.isWallpaperVideo
    readonly property bool _liveVideoFrameReady: !root.isWallpaperVideoLive || (lockVideoLoader.item ? lockVideoLoader.item.videoFrameReady : false)
    readonly property bool wallpaperReady: (root.monitorWallpaperPath === "" || wallpaper.status === Image.Ready || wallpaper.status === Image.Error)
        && (!root._xrayActive || !root.isWallpaperVideoLive || root._liveVideoFrameReady)

    opacity: (!root._canAnimateSurface || root.isEditMode) ? 1.0 : (root._unlocking ? 0.0 : (root._elementsReady ? 1.0 : 0.0))

    function _markLockVideoReady() {
        if (root.isEditMode || root._unlocking || !root.isWallpaperVideo || root.screenName === "") return
        if (root.isWallpaperVideoLive && !root._liveVideoFrameReady) return
        WallpaperConfig.setLockVideoReady(root.screenName, true)
    }

    function _sendUnlockResume() {
        if (root._unlockResumeSent || root.isEditMode || !root.isWallpaperVideo || root.screenName === "") return
        root._unlockResumeSent = true
        var pos = (lockVideoLoader.item && lockVideoLoader.item.currentPositionMs !== undefined)
            ? lockVideoLoader.item.currentPositionMs
            : WallpaperConfig.getLiveVideoPosition(root.screenName, root.monitorWallpaperPath)
        WallpaperConfig.prepareUnlockVideo(root.screenName, root.monitorWallpaperPath, pos)
    }

    on_LiveVideoFrameReadyChanged: {
        if (root._liveVideoFrameReady && root._elementsReady && !root._unlocking && !surfaceOpacityAnim.running) {
            root._markLockVideoReady()
        }
    }

    Behavior on opacity {
        enabled: root._canAnimateSurface
        NumberAnimation {
            id: surfaceOpacityAnim
            duration: 200
            easing.type: Easing.OutCubic
            onRunningChanged: {
                if (!running) {
                    if (root._unlocking && root.context) {
                        root.context.completeUnlock()
                    } else if (root._elementsReady && !root.isEditMode) {
                        root._markLockVideoReady()
                        LockBenchmark.log("LockSurface:" + (root.screenName || "default"), "Surface fade-in completed")
                        LockBenchmark.complete("Lockscreen surface ready")
                    }
                }
            }
        }
    }

    function _tryTriggerElements() {
        var objectsReady = root.editorState ? (root.editorState.objects && root.editorState.objects.length > 0) : true
        if (!root._elementsReady && root.wallpaperReady && objectsReady) {
            LockBenchmark.log("ObjectsLayer:" + (root.screenName || "default"), "Lockscreen scene ready (Wallpaper + Objects)")
            root._elementsReady = true
            elementsSafetyWatchdog.stop()
            if (!root.isEditMode && !root._canAnimateSurface) {
                root._markLockVideoReady()
            }
            if (root.isEditMode || !root._canAnimateSurface) {
                LockBenchmark.complete("Lockscreen scene ready")
            }
        }
    }

    Timer {
        id: elementsSafetyWatchdog
        interval: 500
        running: !root._elementsReady
        repeat: false
        onTriggered: {
            if (!root._elementsReady) {
                LockBenchmark.log("ObjectsLayer:" + (root.screenName || "default"), "Elements safety timeout reached (500ms) - forcing elements ready")
                root._elementsReady = true
                if (root.isEditMode || !root._canAnimateSurface) {
                    LockBenchmark.complete("Elements safety timeout")
                }
            }
        }
    }

    Connections {
        target: root.editorState
        function onObjectsChanged() { root._tryTriggerElements() }
    }

    Connections {
        target: root
        function onWallpaperReadyChanged() { root._tryTriggerElements() }
    }

    function grabFocus() {
        root.updateFocus()
    }

    function updateFocus() {
        var isThisActive = root.isEditMode ? root.isActiveEditorScreen : root.isActiveScreen
        if (!isThisActive) return
        if (root.isEditMode) {
            if (editorState && editorState.passwordTestingActive) {
                hiddenPasswordInput.forceActiveFocus()
            } else {
                root.forceActiveFocus()
            }
        } else {
            hiddenPasswordInput.forceActiveFocus()
        }
    }

    onIsEditModeChanged: {
        root.updateFocus()
        if (!root.isEditMode && typeof LockEnv !== "undefined") {
            LockEnv.clearAllSimOverrides()
        }
    }

    onActiveFocusChanged: {
        if (!activeFocus && editorState) {
            editorState.spacePressed = false
            editorState.ctrlPressed = false
            editorState.shiftPressed = false
            editorState.altPressed = false
        }
    }

    Connections {
        target: root.editorState
        function onPasswordTestingActiveChanged() {
            root.updateFocus()
        }
        function onRequestEditorFocus() {
            if (root.isEditMode && root.isActiveEditorScreen) {
                if (editorState && editorState.passwordTestingActive) {
                    hiddenPasswordInput.forceActiveFocus()
                } else {
                    root.forceActiveFocus()
                }
            }
        }
        function onSelectedObjectIdChanged() {
            if (root.isEditMode && root.isActiveEditorScreen) {
                if (editorState && editorState.passwordTestingActive) {
                    hiddenPasswordInput.forceActiveFocus()
                } else {
                    root.forceActiveFocus()
                }
            }
        }
        function onActiveScreenChanged() {
            if (root.isEditMode) {
                root.updateFocus()
            }
        }
    }

    Component.onDestruction: {
        root._sendUnlockResume()
        if (typeof LockExpressionEngine !== "undefined") {
            LockExpressionEngine.unregisterSurface()
            if (LockExpressionEngine.activeSurfaces <= 0 && LockExpressionEngine.lockContext === root.context) {
                LockExpressionEngine.lockContext = null
            }
        }
    }

    function handleEscapeKey() {
        if (root.isEditMode) {
            if (editorState && editorState.passwordTestingActive) {
                if (root.context && root.context.pendingPowerAction !== "") {
                    root.context.cancelPendingAction()
                    hiddenPasswordInput.text = ""
                    root.context.currentText = ""
                    return true
                }
                editorState.passwordTestingActive = false
                hiddenPasswordInput.text = ""
                if (root.context) root.context.currentText = ""
                root.updateFocus()
                return true
            }
            if (editorState && editorState.contextMenuVisible) {
                editorState.hideContextMenu()
                return true
            }
            if (editorState && (editorState.selectedObjectId !== "" || (editorState.selectedObjectIds && editorState.selectedObjectIds.length > 0))) {
                if (editorState.selectedObject && editorState.selectedObject.groupId) {
                    editorState.selectObject(editorState.selectedObject.groupId, false)
                } else {
                    editorState.selectObject("", false)
                }
                return true
            }
            if (root.isTestMode) {
                if (root.closeWithSignalOnly) {
                    root.testCloseRequested()
                } else {
                    Qt.quit()
                }
            } else {
                root.isEditMode = false
                root.updateFocus()
            }
            return true
        }

        if (root.context && root.context.pendingPowerAction !== "") {
            root.context.cancelPendingAction()
            hiddenPasswordInput.text = ""
            root.context.currentText = ""
            return true
        }
        if (root.isTestMode) {
            if (root.closeWithSignalOnly) {
                root.testCloseRequested()
            } else {
                Qt.quit()
            }
            return true
        }
        hiddenPasswordInput.text = ""
        if (root.context) {
            root.context.currentText = ""
        }
        return true
    }

    function handleKeyEvent(event) {
        if (!event || event.accepted) return
        if (event.key === Qt.Key_Escape) {
            event.accepted = root.handleEscapeKey()
            return
        }
        if (!root.isEditMode) return

        // Si está en modo probar contraseña en el editor, TextInput maneja la escritura
        if (editorState && editorState.passwordTestingActive) {
            if (event.key === Qt.Key_F8 || event.key === Qt.Key_T) {
                if (root.context && root.context.pendingPowerAction !== "") {
                    root.context.cancelPendingAction()
                }
                editorState.passwordTestingActive = false
                hiddenPasswordInput.text = ""
                if (root.context) root.context.currentText = ""
                root.updateFocus()
                event.accepted = true
            }
            return
        }

        // Actualizar modificadores globales en EditorState
        if (event.key === Qt.Key_Shift || (event.modifiers & Qt.ShiftModifier)) editorState.shiftPressed = true
        if (event.key === Qt.Key_Control || (event.modifiers & Qt.ControlModifier)) editorState.ctrlPressed = true
        if (event.key === Qt.Key_Alt || (event.modifiers & Qt.AltModifier)) editorState.altPressed = true

        // Si hay un campo de texto enfocado (renombrando capa o editando slider), permitir que escriba y no interceptar
        if (root.isTextEditingActive()) return

        var isCtrl = !!(event.modifiers & Qt.ControlModifier) || editorState.ctrlPressed
        var isShift = !!(event.modifiers & Qt.ShiftModifier) || editorState.shiftPressed
        var isAlt = !!(event.modifiers & Qt.AltModifier) || editorState.altPressed

        // Paneo con Espacio (Figma / Photoshop style)
        if (event.key === Qt.Key_Space && !event.isAutoRepeat) {
            editorState.spacePressed = true
            event.accepted = true
            return
        }

        // Atajos de Zoom con teclado (Ctrl++, Ctrl+-, Ctrl+0, Ctrl+1)
        if (isCtrl) {
            if (event.key === Qt.Key_Plus || event.key === Qt.Key_Equal) {
                editorState.zoomIn(root.sWidth, root.sHeight)
                event.accepted = true
                return
            }
            if (event.key === Qt.Key_Minus || event.key === Qt.Key_Underscore) {
                editorState.zoomOut(root.sWidth, root.sHeight)
                event.accepted = true
                return
            }
            if (event.key === Qt.Key_0 || event.key === Qt.Key_1) {
                editorState.resetZoom()
                event.accepted = true
                return
            }
        }

        // Copiar (Ctrl+C, Ctrl+Ins)
        if (isCtrl && (event.key === Qt.Key_C || event.key === 0x43 || event.key === Qt.Key_Insert)) {
            editorState.copySelectedObjects()
            event.accepted = true
            return
        }

        // Pegar (Ctrl+V, Shift+Ins)
        if ((isCtrl && (event.key === Qt.Key_V || event.key === 0x56)) || (isShift && event.key === Qt.Key_Insert)) {
            editorState.pasteObjects()
            event.accepted = true
            return
        }

        // Duplicar (Ctrl+D)
        if (isCtrl && (event.key === Qt.Key_D || event.key === 0x44)) {
            editorState.duplicateSelectedObjects()
            event.accepted = true
            return
        }

        // Guardar Preset (Ctrl+S)
        if (isCtrl && (event.key === Qt.Key_S || event.key === 0x53 || event.key === 0x73 || event.text === "s" || event.text === "S")) {
            editorState.saveCurrentPreset()
            event.accepted = true
            return
        }

        // Eliminar (Supr, Delete, Backspace)
        if (event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace) {
            editorState.removeSelectedObjects()
            event.accepted = true
            return
        }

        // Deshacer y Rehacer (Ctrl+Z, Ctrl+Shift+Z, Ctrl+Y, Ctrl+Shift+Y)
        var isZKey = event.key === Qt.Key_Z || event.key === 0x5a || event.key === 0x7a || event.text === "\u001a" || event.text === "z" || event.text === "Z"
        var isYKey = event.key === Qt.Key_Y || event.key === 0x59 || event.key === 0x79 || event.text === "\u0019" || event.text === "y" || event.text === "Y"

        if (isCtrl && isShift && (isZKey || isYKey)) {
            editorState.redo()
            event.accepted = true
            return
        }
        if (isCtrl && !isShift && isYKey) {
            editorState.redo()
            event.accepted = true
            return
        }
        if (isCtrl && !isShift && isZKey) {
            editorState.undo()
            event.accepted = true
            return
        }

        // Agrupar y Desagrupar (Ctrl+G, Ctrl+Shift+G)
        if (isCtrl && isShift && (event.key === Qt.Key_G || event.key === 0x47)) {
            editorState.ungroupSelectedObjects()
            event.accepted = true
            return
        }
        if (isCtrl && (event.key === Qt.Key_G || event.key === 0x47)) {
            editorState.groupSelectedObjects()
            event.accepted = true
            return
        }

        // Bloquear / Desbloquear objeto seleccionado (Ctrl+L)
        if (isCtrl && (event.key === Qt.Key_L || event.key === 0x4c)) {
            if (editorState.selectedObjectId !== "") {
                editorState.toggleObjectLock(editorState.selectedObjectId)
                event.accepted = true
                return
            }
        }

        // Z-Order (Ctrl+], Ctrl+[, ], [)
        if (editorState.selectedObjectId !== "") {
            if (isCtrl && (event.key === Qt.Key_BracketRight || event.text === "]")) {
                editorState.bringToFront(editorState.selectedObjectId)
                event.accepted = true
                return
            }
            if (isCtrl && (event.key === Qt.Key_BracketLeft || event.text === "[")) {
                editorState.sendToBack(editorState.selectedObjectId)
                event.accepted = true
                return
            }
            if (!isCtrl && (event.key === Qt.Key_BracketRight || event.text === "]")) {
                editorState.moveLayerUp(editorState.selectedObjectId)
                event.accepted = true
                return
            }
            if (!isCtrl && (event.key === Qt.Key_BracketLeft || event.text === "[")) {
                editorState.moveLayerDown(editorState.selectedObjectId)
                event.accepted = true
                return
            }
        }

        // Teclas de Función y Toggles de Interfaz
        if (event.key === Qt.Key_F1 || (isCtrl && (event.key === Qt.Key_H || event.key === 0x48))) {
            editorState.hintBarVisible = !editorState.hintBarVisible
            event.accepted = true
            return
        }
        if (event.key === Qt.Key_F2 || (!isCtrl && (event.key === Qt.Key_H || event.key === 0x48))) {
            editorState.hudVisible = !editorState.hudVisible
            if (!editorState.hudVisible) {
                editorState.passwordTestingActive = true
                root.updateFocus()
            } else {
                editorState.passwordTestingActive = false
                hiddenPasswordInput.text = ""
                if (root.context) root.context.currentText = ""
                root.updateFocus()
            }
            event.accepted = true
            return
        }
        if (event.key === Qt.Key_F3 || (!isCtrl && (event.key === Qt.Key_L || event.key === 0x4c))) {
            editorState.layersPanelVisible = !editorState.layersPanelVisible
            event.accepted = true
            return
        }
        if (event.key === Qt.Key_F4 || (!isCtrl && (event.key === Qt.Key_P || event.key === 0x50))) {
            editorState.panelVisible = !editorState.panelVisible
            event.accepted = true
            return
        }
        if (event.key === Qt.Key_F5 || (!isCtrl && (event.key === Qt.Key_G || event.key === 0x47))) {
            editorState.guidelinesVisible = !editorState.guidelinesVisible
            event.accepted = true
            return
        }
        if (event.key === Qt.Key_F6 || (!isCtrl && (event.key === Qt.Key_R || event.key === 0x52))) {
            editorState.resetTransform()
            event.accepted = true
            return
        }
        if (event.key === Qt.Key_F7 || (!isCtrl && (event.key === Qt.Key_X || event.key === 0x58))) {
            editorState.parallaxPreviewEnabled = !editorState.parallaxPreviewEnabled
            root.parallaxPreviewEnabled = editorState.parallaxPreviewEnabled
            event.accepted = true
            return
        }
        if (event.key === Qt.Key_Question || (event.text === "?" && !isCtrl)) {
            editorState.shortcutsModalOpen = !editorState.shortcutsModalOpen
            event.accepted = true
            return
        }
        if (event.key === Qt.Key_F8 || (!isCtrl && (event.key === Qt.Key_T || event.key === 0x54))) {
            editorState.passwordTestingActive = !editorState.passwordTestingActive
            root.updateFocus()
            event.accepted = true
            return
        }

        // Nudge con flechas de dirección (1px / 10px con Shift)
        var step = isShift ? 10 : 1
        if (event.key === Qt.Key_Left) {
            editorState.nudgeSelectedObjects(-step, 0, root.sWidth, root.sHeight)
            event.accepted = true
            return
        }
        if (event.key === Qt.Key_Right) {
            editorState.nudgeSelectedObjects(step, 0, root.sWidth, root.sHeight)
            event.accepted = true
            return
        }
        if (event.key === Qt.Key_Up) {
            editorState.nudgeSelectedObjects(0, -step, root.sWidth, root.sHeight)
            event.accepted = true
            return
        }
        if (event.key === Qt.Key_Down) {
            editorState.nudgeSelectedObjects(0, step, root.sWidth, root.sHeight)
            event.accepted = true
            return
        }
    }

    function handleKeyReleaseEvent(event) {
        if (!event) return
        if (editorState) {
            if (event.key === Qt.Key_Shift) editorState.shiftPressed = false
            if (event.key === Qt.Key_Control) editorState.ctrlPressed = false
            if (event.key === Qt.Key_Alt) {
                editorState.altPressed = false
                editorState.clearAltMeasure()
            }
            if (event.key === Qt.Key_Space) {
                editorState.spacePressed = false
                if (!bgCanvasMouseArea.pressed) {
                    bgCanvasMouseArea.isPanning = false
                }
            }
        }
    }

    Keys.onPressed: (event) => {
        handleKeyEvent(event)
    }

    Keys.onReleased: (event) => {
        handleKeyReleaseEvent(event)
    }

    readonly property var effectiveScreen: root.screen || (context ? context.activeScreen : null) || (Quickshell.screens && Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    readonly property string screenName: targetScreenName !== "" ? targetScreenName : (effectiveScreen ? (effectiveScreen.name || "") : "")

    // Resolucción Reactiva del Wallpaper
    readonly property string monitorCachePath: (screenName !== "") ? (Quickshell.env("HOME") + "/.cache/qs-wallpaper/current_" + screenName) : cachePath
    readonly property string monitorMaskCachePath: (screenName !== "") ? (Quickshell.env("HOME") + "/.cache/qs-wallpaper/current_mask_" + screenName) : (Quickshell.env("HOME") + "/.cache/qs-wallpaper/current_mask")
    readonly property string cachePath: Quickshell.env("HOME") + "/.cache/qs-wallpaper/current"

    property bool _monitorCacheReady: false

    FileView {
        id: monitorCacheFile
        path: root.monitorCachePath
        preload: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root._monitorCacheReady = true
        onLoadFailed: root._monitorCacheReady = true
    }

    FileView {
        id: monitorMaskCacheFile
        path: root.monitorMaskCachePath
        preload: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }

    FileView {
        id: defaultCacheFile
        path: root.cachePath
        preload: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }

    readonly property string monitorWallpaperPath: {
        var p = ""
        try {
            p = monitorCacheFile.text().trim()
        } catch(e) {
            console.warn("[LockSurface] Error leyendo monitorCacheFile:", e)
        }
        if (!p || p === "") {
            if (screenName !== "" && typeof WallpaperConfig !== "undefined") {
                p = WallpaperConfig.getWallpaperForMonitor(screenName) || ""
            }
        }
        if (!p || p === "") {
            // Solo recurrir al wallpaper global si no hay screenName o si el monitorCache ya finalizó y vino vacío
            if (root.screenName === "" || root._monitorCacheReady) {
                try {
                    p = defaultCacheFile.text().trim()
                } catch(e) {
                    console.warn("[LockSurface] Error leyendo defaultCacheFile:", e)
                }
            }
        }
        if (!p || p === "") {
            if (context && typeof context.getWallpaperPath === "function") {
                p = context.getWallpaperPath(screenName) || ""
            }
        }
        if (!p || p === "") {
            if (context && context.wallpaperPath) {
                p = context.wallpaperPath
            }
        }
        if (!p || p === "") {
            if (typeof WallpaperConfig !== "undefined" && WallpaperConfig.wallpaperPath) {
                p = WallpaperConfig.wallpaperPath
            }
        }
        if (!p || p === "") return ""
        return (p.indexOf("://") === -1 && p.indexOf("/") === 0) ? ("file://" + p) : p
    }

    onMonitorWallpaperPathChanged: {
        // En modo normal nunca pedir inferencia de IA. Solo en modo editor.
        if (!root.isEditMode || root.isDepthCutoutSuppressed) return

        if (root.monitorWallpaperPath !== "" && typeof WallpaperMaskService !== "undefined" && root.editorState && root.editorState.objects) {
            for (var i = 0; i < root.editorState.objects.length; i++) {
                var obj = root.editorState.objects[i]
                if (obj.type === "wallpaper_mask" && obj.visible !== false && root.isScreenTargetMatch(obj.targetScreen, root.screen, obj.targetScreenDesc)) {
                    var modelFromObj = (obj.screenModels && obj.screenModels[root.screenName])
                        || (obj.wallpaperModels && obj.wallpaperModels[root.monitorWallpaperPath])
                        || obj.maskModelName
                    var mName = WallpaperMaskService.getEffectiveModelForWallpaper(root.monitorWallpaperPath, modelFromObj)
                    var inv = obj.invertMask ?? false
                    var chokeVal = (obj.maskChoke !== undefined && obj.maskChoke !== null) ? obj.maskChoke : 1.5
                    WallpaperMaskService.ensureMask(root.monitorWallpaperPath, mName, inv, chokeVal, root.screenName)
                }
            }
        }
    }

    // Parallax y Dinámica de Workspaces (Idéntico al original)
    property int _wsEventTrigger: 0

    Connections {
        target: HyprlandEvents
        function onWorkspaceChanged() { root._wsEventTrigger++ }
        function onFocusedMonChanged() { root._wsEventTrigger++ }
        function onMonitorChanged() { root._wsEventTrigger++ }
    }

    readonly property var _monitor: {
        var _e = root._wsEventTrigger
        var _mv = HyprlandEvents.monitorsVersion
        var _mons = (Hyprland.monitors && Hyprland.monitors.values) ? Hyprland.monitors.values : []
        return HyprlandEvents.getMonitor(root.screenName !== "" ? root.screenName : root.effectiveScreen)
    }
    readonly property var _focusedWs: Hyprland.focusedWorkspace
    readonly property var _activeWs: _monitor ? _monitor.activeWorkspace : null
    readonly property int _wsTrigger: {
        var _e = root._wsEventTrigger
        var _wv = HyprlandEvents.workspacesVersion
        var _mv = HyprlandEvents.monitorsVersion
        var _fw = (_focusedWs && _focusedWs.id !== undefined) ? _focusedWs.id : 0
        var _aw = (_activeWs && _activeWs.id !== undefined) ? _activeWs.id : 0
        return _fw | (_aw << 16) | ((_e & 0xFF) << 24)
    }

    readonly property bool isParallaxEnabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && WallpaperConfig.isParallaxEnabledFor(root.screenName)
    readonly property int zoomPercent: WallpaperConfig.getZoomForMonitor(root.screenName)

    // Parallax efectivo: activo en pantalla bloqueada, y en modo editor controlado por editorState.parallaxPreviewEnabled
    property bool parallaxPreviewEnabled: true
    readonly property bool effectiveParallaxEnabled: root.isParallaxEnabled && (root.isEditMode ? (root.editorState ? root.editorState.parallaxPreviewEnabled : root.parallaxPreviewEnabled) : true)

    readonly property real workspaceFrac: {
        var _t = _wsTrigger
        var _wv = HyprlandEvents.workspacesVersion
        var _mv = HyprlandEvents.monitorsVersion
        if (!effectiveParallaxEnabled) return 0
        return HyprlandEvents.getWorkspaceFraction(root.screenName !== "" ? root.screenName : root.effectiveScreen, 10)
    }

    readonly property bool hyprlandReady: ((Hyprland.monitors && Hyprland.monitors.values) ? Hyprland.monitors.values.length > 0 : false)
        || (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id > 0)
        || HyprlandEvents.hasCachedState

    onHyprlandReadyChanged: {
        if (LockBenchmark.loggingEnabled) {
            LockBenchmark.log("Hyprland", "Ready: " + root.hyprlandReady + " - Monitors count: " + ((Hyprland.monitors && Hyprland.monitors.values) ? Hyprland.monitors.values.length : 0) + " - FocusedWs: " + (Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : "null") + " - CachedState: " + HyprlandEvents.hasCachedState)
        }
    }

    onWorkspaceFracChanged: {
        // Silenciado para evitar saturar la consola en cada fotograma
    }

    readonly property real physicalWidth: root.width > 0 ? root.width : ((effectiveScreen && effectiveScreen.width > 0) ? effectiveScreen.width : 1920)
    readonly property real physicalHeight: root.height > 0 ? root.height : ((effectiveScreen && effectiveScreen.height > 0) ? effectiveScreen.height : 1080)
    readonly property real sWidth: (root.isEditMode && editorState && root.isActiveEditorScreen && editorState.screenWidth > 0) ? editorState.screenWidth : root.physicalWidth
    readonly property real sHeight: (root.isEditMode && editorState && root.isActiveEditorScreen && editorState.screenHeight > 0) ? editorState.screenHeight : root.physicalHeight

    readonly property bool isMultiScreen: (Quickshell.screens ? Quickshell.screens.length : 1) > 1
    readonly property bool isPrimaryScreen: (screen === (Quickshell.screens && Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)) || (root.screenName !== "" && Quickshell.screens && Quickshell.screens.length > 0 && root.screenName === Quickshell.screens[0].name)
    readonly property bool isActiveScreen: !isMultiScreen || (context && (context.activeScreen === screen || (context.activeScreen && context.activeScreen.name === root.screenName)))
    readonly property bool isActiveEditorScreen: {
        if (!editorState) return root.isPrimaryScreen
        if (editorState.activeScreen) {
            return (root.screen === editorState.activeScreen) || (root.screenName !== "" && root.screenName === editorState.activeScreen.name)
        }
        return root.isPrimaryScreen
    }

    function getScreenForObject(obj) {
        if (!obj) return root.screen
        var ts = obj.targetScreen ?? "all"
        if (obj.groupId && root.editorState) {
            var grp = root.editorState.getObjectById(obj.groupId)
            if (grp) {
                ts = grp.targetScreen ?? ts
            }
        }
        if (ts === "all" || ts === "primary") {
            return (Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0] : root.screen
        }
        if (ts === "secondary") {
            return (Quickshell.screens && Quickshell.screens.length > 1) ? Quickshell.screens[1] : root.screen
        }
        var screens = Quickshell.screens ?? []
        for (var i = 0; i < screens.length; i++) {
            if (screens[i] && screens[i].name === ts) return screens[i]
        }
        return root.screen
    }

    property real displayScaleOverride: 0.0

    function resolveDisplayScale(sc) {
        if (root.displayScaleOverride > 0.1) {
            return Math.max(0.5, Math.min(3.0, root.displayScaleOverride))
        }
        var _mv = (typeof HyprlandEvents !== "undefined") ? HyprlandEvents.monitorsVersion : 0
        if (root.isEditMode && editorState && (!sc || sc === root.screen) && root.isActiveEditorScreen && editorState.isSimulatedViewport) {
            return Math.max(0.5, Math.min(3.0, Number(editorState.previewScale) || 1.0))
        }
        var target = sc || root.screen
        var sName = (target && target.name) ? target.name : ((!sc || sc === root.screen) ? root.screenName : "")
        var hMon = (sName !== "" && typeof HyprlandEvents !== "undefined") ? HyprlandEvents.getMonitor(sName) : null
        return LockGeometry.resolveScreenDisplayScale(target, hMon)
    }

    // Motor de escalado responsivo respecto a la resolución de referencia (refWidth x refHeight) y escala del monitor
    function getScreenScaleFactor(sc) {
        var rw = (root.editorState && root.editorState.refWidth > 0) ? root.editorState.refWidth : 1920.0
        var rh = (root.editorState && root.editorState.refHeight > 0) ? root.editorState.refHeight : 1080.0
        var dpr = resolveDisplayScale(sc)
        if (!sc || sc === root.screen) {
            return LockGeometry.getScreenScaleFactors(root.sWidth, root.sHeight, rw, rh, dpr).fitMin
        }
        return LockGeometry.getScreenScaleFactors(sc.width, sc.height, rw, rh, dpr).fitMin
    }

    readonly property real displayScale: resolveDisplayScale(root.screen)
    readonly property real monitorScaleFactor: getScreenScaleFactor(root.screen)
    readonly property real screenDpr: Math.max(1.0, root.displayScale)

    Connections {
        target: root.editorState
        ignoreUnknownSignals: true
        function onThumbnailCaptureRequested(presetName, destPath) {
            if (!root.isEditMode || !root.isPrimaryScreen || !root.visible) return
            if (!canvasZoomContainer || canvasZoomContainer.width <= 0 || canvasZoomContainer.height <= 0) return
            canvasZoomContainer.grabToImage(function(res) {
                if (res && res.saveToFile(destPath)) {
                    if (root.editorState && typeof root.editorState.notifyThumbnailSaved === "function") {
                        root.editorState.notifyThumbnailSaved(presetName)
                    }
                }
            }, Qt.size(320, 180))
        }
    }

    // Helper para verificar si existe al menos un widget de campo de contraseña en el layout
    readonly property bool hasPasswordInputWidget: {
        if (!editorState || !editorState.objects) return false
        for (var i = 0; i < editorState.objects.length; i++) {
            var o = editorState.objects[i]
            if (o && o.type === "password_input") return true
        }
        return false
    }

    // Helper de coincidencia de pantalla destino con soporte semántico, EDID/modelo y fallback
    function isScreenTargetMatch(targetScreen, targetSc, targetScreenDesc) {
        var sc = targetSc || root.screen
        var screens = Quickshell.screens ?? []
        var hMon = (sc && sc.name && typeof HyprlandEvents !== "undefined") ? HyprlandEvents.getMonitor(sc.name) : null
        return LockGeometry.isScreenTargetMatch(targetScreen, sc, screens, targetScreenDesc || "", hMon)
    }

    // Pre-carga y Sincronización de Máscaras de Fondo (Depth Cutout)
    readonly property var _activeWpMaskObj: {
        if (root.isDepthCutoutSuppressed) return null
        if (!root.editorState || !root.editorState.objects) return null
        for (var i = 0; i < root.editorState.objects.length; i++) {
            var o = root.editorState.objects[i]
            if (o && o.type === "wallpaper_mask" && (o.visible ?? true) && root.isScreenTargetMatch(o.targetScreen, root.screen, o.targetScreenDesc)) {
                return o
            }
        }
        // Fallback: si no hay ninguna específica para esta pantalla, usar la primera wallpaper_mask visible
        for (var j = 0; j < root.editorState.objects.length; j++) {
            var o2 = root.editorState.objects[j]
            if (o2 && o2.type === "wallpaper_mask" && (o2.visible ?? true)) {
                return o2
            }
        }
        return null
    }

    readonly property string activeMaskPath: {
        if (root.isDepthCutoutSuppressed) return ""
        var _v = (typeof WallpaperMaskService !== "undefined") ? WallpaperMaskService.cacheVersion : 0

        // 1. Primero intentar la máscara exacta del modelo solicitado desde WallpaperMaskService (memoria O(1))
        if (_activeWpMaskObj && root.monitorWallpaperPath !== "" && typeof WallpaperMaskService !== "undefined") {
            var modelFromObj = (_activeWpMaskObj.screenModels && _activeWpMaskObj.screenModels[root.screenName])
                || (_activeWpMaskObj.wallpaperModels && _activeWpMaskObj.wallpaperModels[root.monitorWallpaperPath])
                || _activeWpMaskObj.maskModelName
            var mName = WallpaperMaskService.getEffectiveModelForWallpaper(root.monitorWallpaperPath, modelFromObj)
            var inv = _activeWpMaskObj.invertMask ?? false
            var chokeVal = (_activeWpMaskObj.maskChoke !== undefined && _activeWpMaskObj.maskChoke !== null) ? _activeWpMaskObj.maskChoke : 1.5
            var p = WallpaperMaskService.getMaskPath(root.monitorWallpaperPath, mName, inv, chokeVal)
            if (p && p !== "") return p
        }

        // 2. Fallback al cache de disco de este monitor (FileView)
        var directMask = ""
        try {
            directMask = monitorMaskCacheFile.text().trim()
        } catch(e) {
            console.warn("[LockSurface] Error leyendo monitorMaskCacheFile:", e)
        }
        if (directMask && directMask !== "") return directMask

        // 3. Fallback a WallpaperConfig
        if (typeof WallpaperConfig !== "undefined" && root.screenName !== "") {
            var m = WallpaperConfig.getMaskForMonitor(root.screenName)
            if (m && m !== "") return m
        }

        return ""
    }

    readonly property string monitorMaskPath: root.activeMaskPath

    readonly property bool hasActiveMask: (_activeWpMaskObj !== null)

    onActiveMaskPathChanged: {
        if (!root.isEditMode || root.isDepthCutoutSuppressed) return

        if (root.activeMaskPath === "" && root.hasActiveMask && root.monitorWallpaperPath !== "" && typeof WallpaperMaskService !== "undefined") {
            var modelFromObj = (_activeWpMaskObj.screenModels && _activeWpMaskObj.screenModels[root.screenName])
                || (_activeWpMaskObj.wallpaperModels && _activeWpMaskObj.wallpaperModels[root.monitorWallpaperPath])
                || _activeWpMaskObj.maskModelName
            var mName = WallpaperMaskService.getEffectiveModelForWallpaper(root.monitorWallpaperPath, modelFromObj)
            var inv = _activeWpMaskObj.invertMask ?? false
            var chokeVal = (_activeWpMaskObj.maskChoke !== undefined && _activeWpMaskObj.maskChoke !== null) ? _activeWpMaskObj.maskChoke : 1.5
            WallpaperMaskService.ensureMask(root.monitorWallpaperPath, mName, inv, chokeVal, root.screenName)
        }
    }

    // Filtrado de objetos por pantalla destino y regla de foco
    function isObjectVisibleForScreen(obj) {
        if (!obj || obj.type === "group") return false
        if (obj.visible === false) return false

        // Si el wallpaper está difuminado o reproduciendo video en vivo, no renderizar wallpaper_mask en modo normal ni test
        if (obj.type === "wallpaper_mask" && root.isDepthCutoutSuppressed && !root.isEditMode) return false

        // Si no está en modo edición (o está activo Probar interactivo), ocultar Formas de Contraseña y Grupos Plantilla de Notificación
        if (!root.isEditMode || (root.editorState && (root.editorState.passwordTestingActive || !root.editorState.hudVisible))) {
            var tplRefs = {}
            if (root.editorState && root.editorState.objects) {
                var allObjs = root.editorState.objects
                for (var ti = 0; ti < allObjs.length; ti++) {
                    var to = allObjs[ti]
                    if (to && to.type === "notif_list" && to.templateGroupId) {
                        tplRefs[to.templateGroupId] = true
                    }
                }
            }
            if (obj.isPasswordShapesGroup || obj.isNotifTemplateGroup || tplRefs[obj.id]) return false
            if (obj.groupId && root.editorState) {
                var cur = root.editorState.getObjectById(obj.groupId)
                var guardCur = 0
                while (cur && guardCur++ < 64) {
                    if (cur.isPasswordShapesGroup || cur.isNotifTemplateGroup || tplRefs[cur.id]) return false
                    cur = cur.groupId ? root.editorState.getObjectById(cur.groupId) : null
                }
            }
        }

        // Si estamos en modo edición en la pantalla activa, todos los objetos se muestran en el World Viewport
        if (root.isEditMode && root.isActiveEditorScreen) {
            return true
        }

        // Si pertenece a un grupo, la visibilidad, pantalla destino y regla de foco están subordinadas a la cadena de grupos ancestros
        var curGid = obj.groupId
        var effectiveFm = "always"
        var hasGroupFm = false
        var targetScreenChecked = false

        var guardGid = 0
        while (curGid && root.editorState && guardGid++ < 64) {
            var curGrp = root.editorState.getObjectById(curGid)
            if (!curGrp) break

            var isGrpSel = root.editorState.selectedObjectId === curGrp.id
            var grpVis = isGrpSel ? (root.editorState.visible ?? true) : (curGrp.visible !== false)
            if (!grpVis) return false

            var grpTs = isGrpSel ? (root.editorState.targetScreen ?? "all") : (curGrp.targetScreen ?? "all")
            var grpTsDesc = isGrpSel ? (root.editorState.targetScreenDesc ?? "") : (curGrp.targetScreenDesc ?? "")
            if (!isScreenTargetMatch(grpTs, root.screen, grpTsDesc)) return false
            targetScreenChecked = true

            var curGrpFm = isGrpSel ? (root.editorState.focusMode ?? "always") : (curGrp.focusMode ?? "always")
            if (!hasGroupFm && curGrpFm !== "always") {
                effectiveFm = curGrpFm
                hasGroupFm = true
            }

            curGid = curGrp.groupId
        }

        if (!targetScreenChecked) {
            if (!isScreenTargetMatch(obj.targetScreen, root.screen, obj.targetScreenDesc)) return false
        }

        if (!hasGroupFm) {
            var isSelfSel = root.editorState && root.editorState.selectedObjectId === obj.id
            effectiveFm = isSelfSel ? (root.editorState.focusMode ?? "always") : (obj.focusMode ?? "always")
        }

        if (effectiveFm !== "always") {
            if (root.isEditMode && editorState && editorState.previewFocusFilter !== "realistic") {
                return true
            }
            if (effectiveFm === "focused_only" && !root.isActiveScreen) return false
            if (effectiveFm === "ambient_only" && root.isActiveScreen) return false
        }

        return true
    }

    Component.onCompleted: {
        if (typeof LockExpressionEngine !== "undefined") {
            LockExpressionEngine.registerSurface()
            if (root.context) {
                LockExpressionEngine.lockContext = root.context
            }
            if (root.isEditMode) {
                LockExpressionEngine.allowCommands = true
            }
        }
        root.updateFocus()
        root._tryTriggerElements()
        if (LockBenchmark.loggingEnabled) {
            LockBenchmark.log("LockSurface:" + (root.screenName || "default"), "Created - Screen: " + (root.screen ? root.screen.name : "null") + " (" + Math.round(root.sWidth) + "x" + Math.round(root.sHeight) + ") - Parallax: " + root.effectiveParallaxEnabled + " - Wallpaper: " + root.monitorWallpaperPath)
        }
    }

    onIsActiveScreenChanged: {
        if (isActiveScreen) {
            root.updateFocus()
        } else if (editorState) {
            editorState.spacePressed = false
        }
    }

    MouseArea {
        id: bgCanvasMouseArea
        anchors.fill: parent
        z: -1
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        property real lastMouseX: 0
        property real lastMouseY: 0
        property bool isPanning: false

        cursorShape: {
            if (!root.isEditMode) return Qt.ArrowCursor
            if (isPanning) return Qt.ClosedHandCursor
            if (editorState && (editorState.spacePressed || editorState.altPressed)) return Qt.OpenHandCursor
            return Qt.ArrowCursor
        }

        onWheel: wheel => {
            if (!root.isEditMode || !editorState) { wheel.accepted = false; return }
            var deltaY = wheel.angleDelta ? wheel.angleDelta.y : 0
            var deltaX = wheel.angleDelta ? wheel.angleDelta.x : 0
            if (deltaY === 0 && deltaX === 0) { wheel.accepted = false; return }

            var isCtrl = !!(wheel.modifiers & Qt.ControlModifier) || !!(editorState && editorState.ctrlPressed)
            if (isCtrl) {
                var zoomFactor = deltaY > 0 ? 1.15 : (1.0 / 1.15)
                editorState.applyZoomAt(wheel.x, wheel.y, zoomFactor, root.sWidth, root.sHeight)
                wheel.accepted = true
            } else if (wheel.modifiers & Qt.ShiftModifier || (editorState && editorState.shiftPressed)) {
                editorState.canvasPanX += (deltaY !== 0 ? deltaY : deltaX)
                wheel.accepted = true
            } else {
                if (deltaX !== 0) editorState.canvasPanX += deltaX
                if (deltaY !== 0) editorState.canvasPanY += deltaY
                wheel.accepted = true
            }
        }

        onPressed: mouse => {
            root.updateFocus()
            if (root.isEditMode && editorState) {
                editorState.setActiveScreenDirectly(root.screen)
                var spaceActive = !!(editorState && editorState.spacePressed)
                var altActive = !!(mouse.modifiers & Qt.AltModifier) || !!(editorState && editorState.altPressed)
                if (mouse.button === Qt.MiddleButton || altActive || (spaceActive && mouse.button === Qt.LeftButton)) {
                    isPanning = true
                    lastMouseX = mouse.x
                    lastMouseY = mouse.y
                    mouse.accepted = true
                    return
                }
                if (mouse.button === Qt.RightButton) {
                    editorState.showContextMenu(mouse.x, mouse.y, "")
                    mouse.accepted = true
                    return
                }
                if (editorState.contextMenuVisible) {
                    editorState.hideContextMenu()
                }
                if (editorLoader.item && editorLoader.item.marquee) {
                    var cx = (mouse.x - editorState.canvasPanX) / editorState.canvasZoom
                    var cy = (mouse.y - editorState.canvasPanY) / editorState.canvasZoom
                    editorLoader.item.marquee.startDrag(cx, cy)
                }
            }
        }
        onPositionChanged: mouse => {
            if (root.isEditMode && editorState) {
                if (isPanning) {
                    var dx = mouse.x - lastMouseX
                    var dy = mouse.y - lastMouseY
                    editorState.canvasPanX += dx
                    editorState.canvasPanY += dy
                    lastMouseX = mouse.x
                    lastMouseY = mouse.y
                    return
                }
                if (editorLoader.item && editorLoader.item.marquee) {
                    var cx = (mouse.x - editorState.canvasPanX) / editorState.canvasZoom
                    var cy = (mouse.y - editorState.canvasPanY) / editorState.canvasZoom
                    editorLoader.item.marquee.updateDrag(cx, cy)
                }
            }
        }
        onReleased: mouse => {
            if (isPanning) {
                isPanning = false
                return
            }
            if (root.isEditMode && editorLoader.item && editorLoader.item.marquee) {
                editorLoader.item.marquee.endDrag(mouse.modifiers)
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        color: root.isEditMode ? Theme.color0 : "black"
        z: -2
    }

    function wakeFromIdle() {
        if (root.isEditMode) return
        if (root.context && root.context.isDimmed) {
            root.context.isDimmed = false
        }
        if (typeof PowerManagementService !== "undefined" && PowerManagementService._dpmsOff) {
            PowerManagementService.restoreDpms()
        }
    }

    // Cambio automático de pantalla activa al pasar el puntero del mouse y despertar de atenuación/DPMS
    HoverHandler {
        id: surfaceHover
        onHoveredChanged: {
            if (hovered) {
                root.wakeFromIdle()
            }
            if (hovered && root.screen && root.context && root.context.activeScreen !== root.screen) {
                root.context.activeScreen = root.screen
            }
            if (hovered && root.screen && root.editorState) {
                var sel = root.editorState.selectedObject
                if (!sel || root.isObjectVisibleForScreen(sel)) {
                    root.editorState.setActiveScreenDirectly(root.screen)
                }
            }
        }
        onPointChanged: {
            if (root.context && root.context.isDimmed) {
                root.wakeFromIdle()
            }
        }
    }

    // Contenedor del lienzo (zoom y pan del editor)
    Item {
        id: canvasZoomContainer
        width: root.sWidth
        height: root.sHeight
        clip: false
        transformOrigin: Item.TopLeft
        scale: (root.isEditMode && editorState) ? editorState.canvasZoom : 1.0
        x: (root.isEditMode && editorState) ? editorState.canvasPanX : 0
        y: (root.isEditMode && editorState) ? editorState.canvasPanY : 0

        // Capa 0: fondo de pantalla con parallax y escalado original (recortado al espacio de pantalla)
        Item {
            id: wallpaperClipContainer
            width: root.sWidth
            height: root.sHeight
            clip: true
            z: 0

            Rectangle {
                anchors.fill: parent
                color: root.isEditMode ? ((typeof Theme !== "undefined" && Theme.surfaceBackground) ? Theme.surfaceBackground : Theme.color0) : "black"
                z: -1
            }

            Item {
                id: wallpaper
                property int _fallbackStage: 0
                property string vaultFallbackPath: ""
                property real _capturedInitPosMs: 0

                readonly property string _vaultFallbackFile: (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/cripertoshell/wallpapers/fallback_" + (root.screenName !== "" ? root.screenName : "global")

                FileView {
                    id: lockVaultFallbackFile
                    path: wallpaper._vaultFallbackFile
                    preload: true
                    watchChanges: true
                    printErrors: false
                    onLoaded: {
                        var p = ""
                        try { p = (text() || "").trim() } catch (e) {}
                        wallpaper.vaultFallbackPath = p
                    }
                    onLoadFailed: wallpaper.vaultFallbackPath = ""
                    onFileChanged: reload()
                }

                readonly property alias posterItem: wallpaperImg
                readonly property bool videoFrameReady: root._liveVideoFrameReady
                readonly property int status: wallpaperImg.status
                readonly property real implicitWidth: wallpaperImg.implicitWidth
                readonly property real implicitHeight: wallpaperImg.implicitHeight
                readonly property size sourceSize: wallpaperImg.sourceSize

                function _captureInitPosition() {
                    if (root.isWallpaperVideoLive && root.screenName !== "") {
                        wallpaper._capturedInitPosMs = WallpaperConfig.getLiveVideoPosition(root.screenName, root.monitorWallpaperPath)
                    } else {
                        wallpaper._capturedInitPosMs = 0
                    }
                }

                Image {
                    id: wallpaperImg
                    anchors.fill: parent
                    source: {
                        if (wallpaper._fallbackStage === 0) return WallpaperConfig.getPosterUrl(root.monitorWallpaperPath)
                        if (wallpaper._fallbackStage === 1 && wallpaper.vaultFallbackPath !== "") return "file://" + wallpaper.vaultFallbackPath
                        return Qt.resolvedUrl("../../assets/default-wallpaper.jpg")
                    }
                    fillMode: Image.PreserveAspectCrop
                    smooth: true
                    asynchronous: root.isEditMode
                    cache: false
                    sourceSize.width: Math.min(3840, Math.max(1, Math.round(root.sWidth * root.screenDpr * (root.effectiveParallaxEnabled ? 1.15 : 1.0) * (root.zoomPercent / 100.0))))

                    onStatusChanged: {
                        var stName = status === Image.Ready ? "Ready" : (status === Image.Loading ? "Loading" : (status === Image.Error ? "Error" : "Null"))
                        LockBenchmark.log("Wallpaper:" + (root.screenName || "default"), "Status changed: " + stName + (status === Image.Ready ? (" (" + implicitWidth + "x" + implicitHeight + ") - Pos: (x=" + Math.round(wallpaper.x) + ", y=" + Math.round(wallpaper.y) + ")") : ""))
                        if (status === Image.Error) {
                            if (wallpaper._fallbackStage === 0) {
                                if (root.isWallpaperVideo) {
                                    WallpaperConfig.ensureVideoPoster(root.monitorWallpaperPath)
                                }
                                if (wallpaper.vaultFallbackPath !== "" && ("file://" + wallpaper.vaultFallbackPath) !== WallpaperConfig.getPosterUrl(root.monitorWallpaperPath)) {
                                    wallpaper._fallbackStage = 1
                                } else {
                                    wallpaper._fallbackStage = 2
                                }
                            } else if (wallpaper._fallbackStage === 1) {
                                wallpaper._fallbackStage = 2
                            }
                        }
                        wallpaper._checkReadyForAnim()
                    }
                }

                // Strategy B+ caliente: LockSurface reproduce en su propio contexto Vulkan (sin destruir VA-API de Background)
                // y solo pausa Background cuando el primer frame sincronizado ya está cubriendo la pantalla.
                Loader {
                    id: lockVideoLoader
                    anchors.fill: parent
                    z: 1
                    active: root.isWallpaperVideoLive
                    sourceComponent: WallpaperMediaLayer {
                        anchors.fill: parent
                        source: root.monitorWallpaperPath
                        fallbackPath: wallpaper.vaultFallbackPath
                        screenName: root.screenName
                        videoAllowed: true
                        isHandoverSource: false
                        suppressUnload: true
                        paused: (root.context && root.context.isDimmed) || PowerManagementService._dpmsOff || GamemodeService.gamemodeActive || WallpaperConfig.videoManualPaused || !root.visible
                        unloadWhenPaused: WallpaperConfig.videoUnloadWhenPaused
                        playbackRate: WallpaperConfig.videoPlaybackRate
                        initialPositionMs: WallpaperConfig.getLiveVideoPosition(root.screenName, root.monitorWallpaperPath)
                        sourceSize: wallpaperImg.sourceSize
                    }
                }

                layer.enabled: root.isWallpaperBlurred && HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                layer.effect: MultiEffect {
                    blurEnabled: root.isWallpaperBlurred && HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                    blur: 1.0
                    blurMax: (typeof HyprlandConfig !== "undefined" && HyprlandConfig.quickshellBlurMax > 0) ? HyprlandConfig.quickshellBlurMax : 48.0
                }

                readonly property real _imgW: implicitWidth  > 0 ? implicitWidth  : root.sWidth
                readonly property real _imgH: implicitHeight > 0 ? implicitHeight : root.sHeight

                readonly property real _minScale: {
                    if (_imgW <= 0 || _imgH <= 0) return 1
                    return Math.max(root.sWidth / _imgW, root.sHeight / _imgH)
                }
                readonly property real _zoomMul: root.effectiveParallaxEnabled ? (root.zoomPercent / 100.0) : 1.0
                readonly property real _parallaxFactor: root.effectiveParallaxEnabled ? 1.1 : 1.0
                readonly property real _finalScale: _minScale * _zoomMul * _parallaxFactor

                width:  _imgW > 0 ? Math.ceil(_imgW * _finalScale) : Math.ceil(root.sWidth  * 1.1)
                height: _imgH > 0 ? Math.ceil(_imgH * _finalScale) : Math.ceil(root.sHeight * 1.1)

                property bool useVertical: {
                    if (!root.effectiveParallaxEnabled) return false
                    if (WallpaperConfig.autoVertical && _imgW > 0 && _imgH > _imgW) {
                        return true
                    }
                    return WallpaperConfig.direction === "vertical"
                }

                readonly property real _totalPxX: Math.max(0, width  - root.sWidth)
                readonly property real _totalPxY: Math.max(0, height - root.sHeight)
                readonly property real _centerX: Math.round(-(width - root.sWidth) / 2)
                readonly property real _centerY: Math.round(-(height - root.sHeight) / 2)

                property real _parX: {
                    if (!root.effectiveParallaxEnabled || useVertical) return 0
                    var sign = WallpaperConfig.reverseDirection ? 1 : -1
                    return sign * root.workspaceFrac
                }
                property real _parY: {
                    if (!root.effectiveParallaxEnabled || !useVertical) return 0
                    var sign = WallpaperConfig.reverseDirection ? 1 : -1
                    return sign * root.workspaceFrac
                }

                x: _centerX + _parX * _totalPxX
                y: _centerY + _parY * _totalPxY

                property bool skipAnim: true
                function _checkReadyForAnim() {
                    if (status === Image.Ready && root.hyprlandReady) {
                        animEnableTimer.restart()
                    }
                }
                Component.onCompleted: {
                    _captureInitPosition()
                    _checkReadyForAnim()
                }
                Connections {
                    target: root
                    function onMonitorWallpaperPathChanged() {
                        wallpaper._fallbackStage = 0
                        wallpaper._captureInitPosition()
                    }
                    function onIsWallpaperVideoLiveChanged() {
                        wallpaper._captureInitPosition()
                    }
                    function onScreenNameChanged() {
                        wallpaper._captureInitPosition()
                    }
                    function onHyprlandReadyChanged() {
                        wallpaper._checkReadyForAnim()
                    }
                }
                Timer {
                    id: animEnableTimer
                    interval: 200
                    running: false
                    repeat: false
                    onTriggered: {
                        wallpaper.skipAnim = false
                        LockBenchmark.log("Wallpaper:" + (root.screenName || "default"), "Parallax animation cooldown finished - Smooth transitions enabled")
                    }
                }

                Behavior on x {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !wallpaper.skipAnim
                    NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
                }
                Behavior on y {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !wallpaper.skipAnim
                    NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
                }
            }
        }

    // Fondos de otras pantallas en vista mundial (world viewport)
    Repeater {
        id: secondaryScreensRepeater
        model: (root.isEditMode && Quickshell.screens && Quickshell.screens.length > 1)
               ? Quickshell.screens
               : []
        delegate: Item {
            id: secArtboard
            required property var modelData
            readonly property bool isCur: (modelData === root.screen) || (root.screenName !== "" && modelData && root.screenName === modelData.name)
            visible: !isCur
            x: modelData ? (modelData.x - (root.screen ? root.screen.x : 0)) : 0
            y: modelData ? (modelData.y - (root.screen ? root.screen.y : 0)) : 0
            width: (modelData && modelData.width > 0) ? modelData.width : 1920
            height: (modelData && modelData.height > 0) ? modelData.height : 1080
            clip: true

            // Fondo del wallpaper de esa pantalla secundaria
            Image {
                id: secWallpaper
                anchors.fill: parent
                source: {
                    if (!secArtboard.visible) return ""
                    var sName = secArtboard.modelData ? secArtboard.modelData.name : ""
                    var p = (context && typeof context.getWallpaperPath === "function") ? (context.getWallpaperPath(sName) || "") : ""
                    if (!p || p === "") p = (sName && typeof WallpaperConfig !== "undefined") ? (WallpaperConfig.getWallpaperForMonitor(sName) || "") : ""
                    if (!p || p === "") p = root.monitorWallpaperPath
                    return WallpaperConfig.getPosterUrl(p)
                }
                fillMode: Image.PreserveAspectCrop
                smooth: true
                asynchronous: root.isEditMode
                cache: false
                sourceSize.width: Math.round(secArtboard.width > 0 ? secArtboard.width : 1920)

                layer.enabled: root.isWallpaperBlurred && HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                layer.effect: MultiEffect {
                    blurEnabled: root.isWallpaperBlurred && HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                    blur: 1.0
                    blurMax: (typeof HyprlandConfig !== "undefined" && HyprlandConfig.quickshellBlurMax > 0) ? HyprlandConfig.quickshellBlurMax : 48.0
                }
            }

            // Tinte de contraste sutil para el artboard
            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0.04, 0.04, 0.08, 0.20)
            }

            // Capa de elementos del artboard secundario
            LockscreenObjectsLayer {
                id: secObjectsLayer
                anchors.fill: parent
                z: 1
                screen: secArtboard.modelData
                screenName: secArtboard.modelData ? secArtboard.modelData.name : ""
                sWidth: secArtboard.width
                sHeight: secArtboard.height
                monitorScaleFactor: root.getScreenScaleFactor(secArtboard.modelData)
                displayScale: root.resolveDisplayScale(secArtboard.modelData)
                screenDpr: Math.max(1.0, root.resolveDisplayScale(secArtboard.modelData))
                wallpaperItem: secWallpaper
                wallpaperPath: secWallpaper.source ? secWallpaper.source.toString() : ""
                editorState: root.editorState
                isEditMode: true
                context: root.context
                effectiveParallaxEnabled: false
                elementsReady: true
                isSecondaryArtboard: true
            }
        }
    }

    // Capas de elementos (multi-objetos dinámicos - capa z: 1)
    LockscreenObjectsLayer {
        id: objectsLayer
        anchors.fill: parent
        z: 1
        screen: root.screen
        screenName: root.screenName
        sWidth: root.sWidth
        sHeight: root.sHeight
        monitorScaleFactor: root.getScreenScaleFactor(root.screen)
        displayScale: root.displayScale
        screenDpr: root.screenDpr
        wallpaperItem: wallpaper
        wallpaperPath: root.monitorWallpaperPath
        editorState: root.editorState
        isEditMode: root.isEditMode
        isTestMode: root.isTestMode
        isWallpaperVideoLive: root.isWallpaperVideoLive
        context: root.context
        effectiveParallaxEnabled: root.effectiveParallaxEnabled
        elementsReady: root._elementsReady
        isSecondaryArtboard: false
        onInputClicked: {
            if (!root.isEditMode) hiddenPasswordInput.forceActiveFocus()
        }
        onSubmitClicked: {
            if (!root.isEditMode) hiddenPasswordInput.forceActiveFocus()
        }
        onActionTriggered: act => {
            if (!root.isEditMode && root.context) hiddenPasswordInput.forceActiveFocus()
        }
    }
    }

    // Suite del editor visual (superior z: 1000 - siempre por encima de objetos)
    Loader {
        id: editorLoader
        anchors.fill: parent
        active: root.isEditMode && root.editorState !== null
        z: 1000
        source: (root.isEditMode && root.editorState !== null) ? Qt.resolvedUrl("editor/EditorOverlay.qml") : ""

        Binding {
            target: (editorLoader.status === Loader.Ready) ? editorLoader.item : null
            property: "screen"
            value: root.screen
            when: editorLoader.status === Loader.Ready
        }
        Binding {
            target: (editorLoader.status === Loader.Ready) ? editorLoader.item : null
            property: "stateRef"
            value: root.editorState
            when: editorLoader.status === Loader.Ready
        }
        Binding {
            target: (editorLoader.status === Loader.Ready) ? editorLoader.item : null
            property: "underLayer"
            value: wallpaper
            when: editorLoader.status === Loader.Ready
        }
        Binding {
            target: (editorLoader.status === Loader.Ready) ? editorLoader.item : null
            property: "wallpaperItem"
            value: wallpaper
            when: editorLoader.status === Loader.Ready
        }
        Binding {
            target: (editorLoader.status === Loader.Ready) ? editorLoader.item : null
            property: "wallpaperPath"
            value: root.monitorWallpaperPath
            when: editorLoader.status === Loader.Ready
        }
        Binding {
            target: (editorLoader.status === Loader.Ready) ? editorLoader.item : null
            property: "screenWidth"
            value: root.sWidth
            when: editorLoader.status === Loader.Ready
        }
        Binding {
            target: (editorLoader.status === Loader.Ready) ? editorLoader.item : null
            property: "screenHeight"
            value: root.sHeight
            when: editorLoader.status === Loader.Ready
        }
        Binding {
            target: (editorLoader.status === Loader.Ready) ? editorLoader.item : null
            property: "hudWidth"
            value: root.physicalWidth
            when: editorLoader.status === Loader.Ready
        }
        Binding {
            target: (editorLoader.status === Loader.Ready) ? editorLoader.item : null
            property: "hudHeight"
            value: root.physicalHeight
            when: editorLoader.status === Loader.Ready
        }
        Binding {
            target: (editorLoader.status === Loader.Ready) ? editorLoader.item : null
            property: "screenName"
            value: root.screenName
            when: editorLoader.status === Loader.Ready
        }
        Binding {
            target: (editorLoader.status === Loader.Ready) ? editorLoader.item : null
            property: "isPrimaryScreen"
            value: root.isPrimaryScreen
            when: editorLoader.status === Loader.Ready
        }
        Binding {
            target: (editorLoader.status === Loader.Ready) ? editorLoader.item : null
            property: "monitorScaleFactor"
            value: root.monitorScaleFactor
            when: editorLoader.status === Loader.Ready
        }
        Binding {
            target: (editorLoader.status === Loader.Ready) ? editorLoader.item : null
            property: "displayScale"
            value: root.displayScale
            when: editorLoader.status === Loader.Ready
        }
        Binding {
            target: (editorLoader.status === Loader.Ready) ? editorLoader.item : null
            property: "isParallaxPreviewEnabled"
            value: root.parallaxPreviewEnabled
            when: editorLoader.status === Loader.Ready
        }
        Binding {
            target: (editorLoader.status === Loader.Ready) ? editorLoader.item : null
            property: "isGlobalParallaxEnabled"
            value: root.isParallaxEnabled
            when: editorLoader.status === Loader.Ready
        }
        Binding {
            target: (editorLoader.status === Loader.Ready) ? editorLoader.item : null
            property: "wallpaperParallaxX"
            value: wallpaper.x - wallpaper._centerX
            when: editorLoader.status === Loader.Ready
        }
        Binding {
            target: (editorLoader.status === Loader.Ready) ? editorLoader.item : null
            property: "wallpaperParallaxY"
            value: wallpaper.y - wallpaper._centerY
            when: editorLoader.status === Loader.Ready
        }
        Binding {
            target: (editorLoader.status === Loader.Ready) ? editorLoader.item : null
            property: "wallpaperZoomFactor"
            value: (wallpaper._imgW > 0 && wallpaper._minScale > 0) ? (wallpaper.width / (wallpaper._imgW * wallpaper._minScale)) : 1.0
            when: editorLoader.status === Loader.Ready
        }
    }

    function isTextEditingActive() {
        if (root.isEditMode && editorState && editorState.passwordTestingActive) {
            return true
        }
        var win = root.windowRef || root.Window.window
        var af = win ? win.activeFocusItem : null
        if (!af || af === hiddenPasswordInput || af === root || (win && af === win.contentItem)) return false
        return (af.cursorPosition !== undefined || af.echoMode !== undefined)
    }

    // Zoom dinámico con rueda del ratón (Ctrl+Wheel) y Desplazamiento (Pan de lienzo)
    WheelHandler {
        id: zoomWheelHandler
        enabled: root.isEditMode
        target: null
        acceptedModifiers: Qt.NoModifier | Qt.ControlModifier | Qt.ShiftModifier
        onWheel: event => {
            if (!editorState) { event.accepted = false; return }

            var deltaY = event.angleDelta ? event.angleDelta.y : 0
            var deltaX = event.angleDelta ? event.angleDelta.x : 0
            if (deltaY === 0 && deltaX === 0) { event.accepted = false; return }

            var isCtrl = !!(event.modifiers & Qt.ControlModifier) || !!(editorState && editorState.ctrlPressed)
            if (isCtrl) {
                // Modo Zoom: Zoom in / Zoom out en el punto del cursor
                var zoomFactor = deltaY > 0 ? 1.15 : (1.0 / 1.15)
                var mx = (event.position && event.position.x !== undefined) ? event.position.x : ((event.x !== undefined) ? event.x : zoomWheelHandler.point.position.x)
                var my = (event.position && event.position.y !== undefined) ? event.position.y : ((event.y !== undefined) ? event.y : zoomWheelHandler.point.position.y)
                editorState.applyZoomAt(mx, my, zoomFactor, root.sWidth, root.sHeight)
                event.accepted = true
            } else if (event.modifiers & Qt.ShiftModifier || (editorState && editorState.shiftPressed)) {
                // Shift+Wheel: Pan horizontal
                editorState.canvasPanX += (deltaY !== 0 ? deltaY : deltaX)
                event.accepted = true
            } else {
                // Wheel normal o touchpad two-finger scroll: Pan vertical / bidireccional
                if (deltaX !== 0) editorState.canvasPanX += deltaX
                if (deltaY !== 0) editorState.canvasPanY += deltaY
                event.accepted = true
            }
        }
    }

    // Zoom gestual con touchpad (Pinch to Zoom)
    PinchHandler {
        id: pinchZoomHandler
        enabled: root.isEditMode
        target: null
        property real previousScale: 1.0
        onGrabChanged: (transition, point) => {
            if (transition === PointerDevice.GrabExclusive || transition === PointerDevice.GrabPassive) {
                previousScale = 1.0
            }
        }
        onScaleChanged: (delta) => {
            if (!editorState) return
            var factor = delta / (previousScale > 0 ? previousScale : 1.0)
            previousScale = delta
            var px = pinchZoomHandler.centroid.position.x
            var py = pinchZoomHandler.centroid.position.y
            editorState.applyZoomAt(px, py, factor, root.sWidth, root.sHeight)
        }
    }

    // Captura de teclado / contraseña
    TextInput {
        id: hiddenPasswordInput
        visible: !root.isEditMode || (editorState && editorState.passwordTestingActive)
        opacity: 0
        width: 1
        height: 1
        anchors.centerIn: parent
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeBody
        echoMode: TextInput.Password
        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
        focus: visible && enabled && root.isActiveScreen
        enabled: root.context ? (!root.context.unlockInProgress && (!root.isEditMode || (editorState && editorState.passwordTestingActive))) : false

        onTextChanged: {
            root.wakeFromIdle()
            if (root.context && root.context.currentText !== text) {
                root.context.currentText = text
            }
        }

        onAccepted: {
            if (root.context) {
                root.context.tryUnlock()
            }
        }

        Connections {
            target: root.context
            function onCurrentTextChanged() {
                if (root.context && hiddenPasswordInput.text !== root.context.currentText) {
                    hiddenPasswordInput.text = root.context.currentText
                }
            }
            function onUnlockInProgressChanged() {
                if (root.context && !root.context.unlockInProgress) {
                    root.updateFocus()
                }
            }
            function onPendingPowerActionChanged() {
                if (root.context && root.context.pendingPowerAction !== "") {
                    hiddenPasswordInput.forceActiveFocus()
                }
            }
        }

        Keys.onPressed: (event) => {
            root.wakeFromIdle()
            if (typeof OsdManager === "undefined") {
                if (event.key === Qt.Key_CapsLock) {
                    if (root.context) {
                        root.context.capsLockActive = !root.context.capsLockActive
                    }
                } else if (event.text && event.text.length === 1) {
                    var ch = event.text
                    var isLetter = (ch >= "a" && ch <= "z") || (ch >= "A" && ch <= "Z")
                    if (isLetter) {
                        var isUpper = (ch === ch.toUpperCase())
                        var shifted = !!(event.modifiers & Qt.ShiftModifier)
                        var detectedCaps = shifted ? !isUpper : isUpper
                        if (root.context && root.context.capsLockActive !== detectedCaps) {
                            root.context.capsLockActive = detectedCaps
                        }
                    }
                }
            }

            if (event.key === Qt.Key_Escape) {
                event.accepted = root.handleEscapeKey()
                return
            }

            // Exclusividad mutua: En modo probar contraseña, NO interceptar atajos de edición.
            // Sólo Escape o F8 permiten conmutar/salir de dicho modo.
            if (root.isEditMode && editorState && editorState.passwordTestingActive) {
                if (event.key === Qt.Key_F8) {
                    editorState.passwordTestingActive = false
                    hiddenPasswordInput.text = ""
                    if (root.context) root.context.currentText = ""
                    root.updateFocus()
                    event.accepted = true
                    return
                }
                // Permitir que TextInput procese libremente la escritura de contraseña
                return
            }
        }
    }

    // Overlay de atenuación por inactividad en lockscreen (DPMS wake-safe, sin touches en blur/hyprsunset)
    Rectangle {
        id: lockIdleDimOverlay
        anchors.fill: parent
        z: 5000
        color: "#000000"
        opacity: (!root.isEditMode && root.context && root.context.isDimmed) ? 0.72 : 0.0
        visible: opacity > 0.001
        Behavior on opacity {
            enabled: !root.isEditMode && LockEnv.animationsAllowed
            NumberAnimation { duration: 600; easing.type: Easing.InOutCubic }
        }
    }

    // TRANSICIÓN DE SALIDA AL DESBLOQUEAR (Fade-out nativo sin capturas grim)
    Connections {
        target: root.context
        function onUnlockReady() {
            root._sendUnlockResume()
            if (root.isEditMode || !root._canAnimateSurface || root.opacity <= 0.01) {
                if (root.context) root.context.completeUnlock()
                return
            }
            root._unlocking = true
        }
    }

    // Feedback visual de intento de desbloqueo (fallback solo si no hay widget propio)
    Item {
        anchors.fill: parent
        visible: !root.isEditMode && !root.hasPasswordInputWidget

        Row {
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: 80
            }
            spacing: 8
            opacity: 0.10
            visible: root.context && root.context.currentText && root.context.currentText.length > 0 && !root.context.unlockInProgress

            Repeater {
                model: (root.context && root.context.currentText) ? Math.min(root.context.currentText.length, 24) : 0
                Rectangle {
                    width: 10
                    height: 10
                    radius: 5
                    color: Theme.accent
                }
            }
        }
    }
}
