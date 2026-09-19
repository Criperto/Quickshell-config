import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import quickshell 1.0
import "widgets"

Item {
    id: root
    focus: true
    Keys.enabled: true
    Keys.priority: Keys.BeforeItem

    required property var screen
    required property var context
    property string targetScreenName: ""
    property var windowRef: null
    property var editorState: null
    property bool isEditMode: false
    property bool isTestMode: false
    property bool _elementsReady: false
    readonly property bool wallpaperReady: (root.monitorWallpaperPath === "" || wallpaper.status === Image.Ready)

    function _tryTriggerElements() {
        if (!root._elementsReady && root.hyprlandReady && root.wallpaperReady && root.maskReady && (root.editorState ? (root.editorState.objects && root.editorState.objects.length > 0) : true)) {
            LockBenchmark.log("ObjectsLayer:" + (root.screenName || "default"), "Lockscreen scene ready (Wallpaper + Hyprland + Mask + Objects)")
            root._elementsReady = true
            elementsFadeTimer.stop()
        }
    }

    Timer {
        id: elementsFadeTimer
        interval: 30
        running: !root._elementsReady
        repeat: true
        onTriggered: root._tryTriggerElements()
    }

    Connections {
        target: root
        function onHyprlandReadyChanged() { root._tryTriggerElements() }
        function onMaskReadyChanged() { root._tryTriggerElements() }
    }

    Connections {
        target: root.editorState
        function onObjectsChanged() { root._tryTriggerElements() }
    }

    Connections {
        target: wallpaper
        function onStatusChanged() { root._tryTriggerElements() }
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

    function handleKeyEvent(event) {
        if (!event || event.accepted) return
        if (!root.isEditMode) return

        // Si está en modo probar contraseña en el editor, TextInput maneja la escritura
        if (editorState && editorState.passwordTestingActive) {
            if (event.key === Qt.Key_Escape || event.key === Qt.Key_F8 || event.key === Qt.Key_T) {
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

        // Escape: deseleccionar, cerrar menú contextual o salir
        if (event.key === Qt.Key_Escape) {
            if (editorState.contextMenuVisible) {
                editorState.hideContextMenu()
                event.accepted = true
                return
            }
            if (editorState.selectedObjectId !== "" || (editorState.selectedObjectIds && editorState.selectedObjectIds.length > 0)) {
                if (editorState.selectedObject && editorState.selectedObject.groupId) {
                    editorState.selectObject(editorState.selectedObject.groupId, false)
                } else {
                    editorState.selectObject("", false)
                }
                event.accepted = true
                return
            }
            if (root.isTestMode) {
                Qt.quit()
            } else {
                root.isEditMode = false
                root.updateFocus()
            }
            event.accepted = true
            return
        }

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
            root.parallaxPreviewEnabled = !root.parallaxPreviewEnabled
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

    // ── Resolucción Reactiva del Wallpaper ──────────────────────────────────
    readonly property string monitorCachePath: (screenName !== "") ? (Quickshell.env("HOME") + "/.cache/qs-wallpaper/current_" + screenName) : cachePath
    readonly property string cachePath: Quickshell.env("HOME") + "/.cache/qs-wallpaper/current"

    property bool _monitorCacheReady: false

    // Lectura sincrónica en T=0ms para evitar la carga doble de wallpaper (global primero, monitor después)
    property string _monitorCacheSyncPath: {
        if (root.screenName === "") return ""
        try {
            var txt = Quickshell.readFile(root.monitorCachePath)
            if (txt && txt.trim() !== "") return txt.trim()
        } catch(e) {}
        return ""
    }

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
        id: defaultCacheFile
        path: root.cachePath
        preload: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }

    readonly property string monitorWallpaperPath: {
        // Prioridad 1: Lectura sincrónica instantánea del wallpaper del monitor (T=0ms)
        var p = root._monitorCacheSyncPath
        // Prioridad 2: FileView asíncrona (para actualizaciones en caliente)
        if (!p || p === "") {
            try { p = monitorCacheFile.text().trim() } catch(e) {}
        }
        if (!p || p === "") {
            if (screenName !== "") {
                p = WallpaperConfig.getWallpaperForMonitor(screenName) || ""
            }
        }
        if (!p || p === "") {
            // Solo recurrir al wallpaper global si no hay screenName o si el monitorCache ya finalizó y vino vacío
            if (root.screenName === "" || root._monitorCacheReady) {
                try { p = defaultCacheFile.text().trim() } catch(e) {}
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
        if (root.editorState && root.monitorWallpaperPath !== "") {
            root.editorState.activeWallpaperPath = root.monitorWallpaperPath
        }
        // Disparar ensureMask para todos los wallpaper_mask cuando el path se resuelve.
        // En modo producción (WlSessionLock), el FileView carga async y el path no está
        // listo cuando Component.onCompleted del delegate ya se ejecutó.
        if (root.monitorWallpaperPath !== "" && typeof WallpaperMaskService !== "undefined" && root.editorState && root.editorState.objects) {
            for (var i = 0; i < root.editorState.objects.length; i++) {
                var obj = root.editorState.objects[i]
                if (obj.type === "wallpaper_mask" && obj.visible !== false) {
                    var mName = obj.maskModelName || WallpaperMaskService.defaultModel
                    var inv = obj.invertMask ?? false
                    var chokeVal = (obj.maskChoke !== undefined && obj.maskChoke !== null) ? obj.maskChoke : 1.5
                    WallpaperMaskService.ensureMask(root.monitorWallpaperPath, mName, inv, chokeVal)
                }
            }
        }
    }

    // ── Parallax y Dinámica de Workspaces (Idéntico al original) ─────────────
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

    readonly property bool isParallaxEnabled: Theme.animationsEnabled && WallpaperConfig.isParallaxEnabledFor(root.screenName)
    readonly property int zoomPercent: WallpaperConfig.getZoomForMonitor(root.screenName)

    // Parallax efectivo: activo en pantalla bloqueada, y en modo editor controlado por parallaxPreviewEnabled local
    property bool parallaxPreviewEnabled: true
    readonly property bool effectiveParallaxEnabled: root.isParallaxEnabled && (root.isEditMode ? root.parallaxPreviewEnabled : true)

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
        LockBenchmark.log("Hyprland", "Ready: " + root.hyprlandReady + " - Monitors count: " + ((Hyprland.monitors && Hyprland.monitors.values) ? Hyprland.monitors.values.length : 0) + " - FocusedWs: " + (Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : "null") + " - CachedState: " + HyprlandEvents.hasCachedState)
    }

    onWorkspaceFracChanged: {
        LockBenchmark.log("Parallax:" + (root.screenName || "default"), "Fraction: " + root.workspaceFrac.toFixed(4) + " (ParallaxEnabled: " + root.effectiveParallaxEnabled + ")")
    }

    readonly property real sWidth: root.width > 0 ? root.width : ((effectiveScreen && effectiveScreen.width > 0) ? effectiveScreen.width : 1920)
    readonly property real sHeight: root.height > 0 ? root.height : ((effectiveScreen && effectiveScreen.height > 0) ? effectiveScreen.height : 1080)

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

    // Motor de escalado responsivo respecto a altura base 1080p
    readonly property real monitorScaleFactor: (root.sHeight > 0 ? root.sHeight : 1080) / 1080.0

    // Helper para verificar si existe al menos un widget de campo de contraseña en el layout
    readonly property bool hasPasswordInputWidget: {
        if (!editorState || !editorState.objects) return false
        for (var i = 0; i < editorState.objects.length; i++) {
            var o = editorState.objects[i]
            if (o && o.type === "password_input") return true
        }
        return false
    }

    // Helper de coincidencia de pantalla destino con soporte semántico y fallback
    function isScreenTargetMatch(targetScreen) {
        var ts = targetScreen ?? "all"
        if (ts === "all") return true
        if (ts === "primary") return root.isPrimaryScreen
        if (ts === "secondary") {
            var screens = Quickshell.screens ?? []
            if (screens.length > 1) {
                return (root.screen === screens[1]) || (root.screenName !== "" && screens[1] && root.screenName === screens[1].name)
            }
            // Si solo hay 1 pantalla conectada, fallback a la primaria para no perder el elemento
            return root.isPrimaryScreen
        }
        // Si se especificó un nombre de monitor explícito (ej. "HEADLESS-1")
        if (root.screenName !== "" && ts === root.screenName) return true

        // Comprobar si el monitor especificado existe físicamente en Quickshell.screens
        var allScreens = Quickshell.screens ?? []
        var exists = false
        for (var i = 0; i < allScreens.length; i++) {
            if (allScreens[i] && allScreens[i].name === ts) {
                exists = true
                break
            }
        }
        // Si el monitor no existe en esta máquina, fallback a la pantalla primaria
        if (!exists) {
            return root.isPrimaryScreen
        }
        return false
    }

    // ── Pre-carga y Sincronización de Máscaras de Fondo (Depth Cutout) ────────
    readonly property var _activeWpMaskObj: {
        if (!root.editorState || !root.editorState.objects) return null
        for (var i = 0; i < root.editorState.objects.length; i++) {
            var o = root.editorState.objects[i]
            if (o && o.type === "wallpaper_mask" && (o.visible ?? true) && root.isScreenTargetMatch(o.targetScreen)) {
                return o
            }
        }
        return null
    }

    readonly property string activeMaskPath: {
        if (!_activeWpMaskObj || root.monitorWallpaperPath === "" || typeof WallpaperMaskService === "undefined") return ""
        var mName = _activeWpMaskObj.maskModelName || WallpaperMaskService.defaultModel
        var inv = _activeWpMaskObj.invertMask ?? false
        var chokeVal = (_activeWpMaskObj.maskChoke !== undefined && _activeWpMaskObj.maskChoke !== null) ? _activeWpMaskObj.maskChoke : 1.5
        var p = WallpaperMaskService.getMaskPath(root.monitorWallpaperPath, mName, inv, chokeVal)
        return p || ""
    }

    readonly property bool hasActiveMask: (_activeWpMaskObj !== null)
    property bool _maskTimeoutReached: false

    onActiveMaskPathChanged: {
        if (root.activeMaskPath === "" && root.hasActiveMask && root.monitorWallpaperPath !== "" && typeof WallpaperMaskService !== "undefined") {
            var mName = _activeWpMaskObj.maskModelName || WallpaperMaskService.defaultModel
            var inv = _activeWpMaskObj.invertMask ?? false
            var chokeVal = (_activeWpMaskObj.maskChoke !== undefined && _activeWpMaskObj.maskChoke !== null) ? _activeWpMaskObj.maskChoke : 1.5
            WallpaperMaskService.ensureMask(root.monitorWallpaperPath, mName, inv, chokeVal)
        }
    }

    Timer {
        id: maskTimeoutTimer
        interval: 1200
        running: !root._elementsReady && root.hasActiveMask && !root.maskReady
        repeat: false
        onTriggered: {
            root._maskTimeoutReached = true
            root._tryTriggerElements()
        }
    }

    readonly property bool maskReady: (!hasActiveMask || _maskTimeoutReached || (activeMaskPath !== "" && maskPreload.status === Image.Ready))

    Image {
        id: maskPreload
        source: root.activeMaskPath !== "" ? ("file://" + root.activeMaskPath) : ""
        fillMode: Image.PreserveAspectCrop
        smooth: true
        asynchronous: true
        cache: true
        visible: false
        onStatusChanged: {
            if (status === Image.Ready) {
                LockBenchmark.log("MaskPreload:" + (root.screenName || "default"), "Cutout mask loaded & cached (" + implicitWidth + "x" + implicitHeight + ")")
            }
            root._tryTriggerElements()
        }
    }

    // Filtrado de objetos por pantalla destino y regla de foco
    function isObjectVisibleForScreen(obj) {
        if (!obj || obj.type === "group") return false
        if (obj.visible === false) return false

        // Si no está en modo edición, ocultar objetos pertenecientes a la paleta de Formas de Contraseña
        if (!root.isEditMode) {
            if (obj.isPasswordShapesGroup) return false
            if (obj.groupId && root.editorState) {
                var cur = root.editorState.getObjectById(obj.groupId)
                while (cur) {
                    if (cur.isPasswordShapesGroup) return false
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

        while (curGid && root.editorState) {
            var curGrp = root.editorState.getObjectById(curGid)
            if (!curGrp) break

            var isGrpSel = root.editorState.selectedObjectId === curGrp.id
            var grpVis = isGrpSel ? (root.editorState.visible ?? true) : (curGrp.visible !== false)
            if (!grpVis) return false

            var grpTs = isGrpSel ? (root.editorState.targetScreen ?? "all") : (curGrp.targetScreen ?? "all")
            if (!isScreenTargetMatch(grpTs)) return false
            targetScreenChecked = true

            var curGrpFm = isGrpSel ? (root.editorState.focusMode ?? "always") : (curGrp.focusMode ?? "always")
            if (!hasGroupFm && curGrpFm !== "always") {
                effectiveFm = curGrpFm
                hasGroupFm = true
            }

            curGid = curGrp.groupId
        }

        if (!targetScreenChecked) {
            if (!isScreenTargetMatch(obj.targetScreen)) return false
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
        if (root._monitorCacheSyncPath !== "") {
            root._monitorCacheReady = true
        }
        root.updateFocus()
        if (root.editorState && root.monitorWallpaperPath !== "") {
            root.editorState.activeWallpaperPath = root.monitorWallpaperPath
        }
        LockBenchmark.log("LockSurface:" + (root.screenName || "default"), "Created - Screen: " + (root.screen ? root.screen.name : "null") + " (" + Math.round(root.sWidth) + "x" + Math.round(root.sHeight) + ") - Parallax: " + root.effectiveParallaxEnabled + " - Wallpaper: " + root.monitorWallpaperPath)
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
            if (!root.isEditMode || !editorState) return
            var deltaY = wheel.angleDelta ? wheel.angleDelta.y : 0
            var deltaX = wheel.angleDelta ? wheel.angleDelta.x : 0
            if (deltaY === 0 && deltaX === 0) return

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

    // Cambio automático de pantalla activa al pasar el puntero del mouse
    HoverHandler {
        id: surfaceHover
        onHoveredChanged: {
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
    }

    // ─────────────────────────────────────────────────────────────────────────
    // CONTENEDOR DEL LIENZO (ZOOM Y PAN DEL EDITOR)
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        id: canvasZoomContainer
        width: root.sWidth
        height: root.sHeight
        clip: false
        transformOrigin: Item.TopLeft
        scale: (root.isEditMode && editorState && root.isActiveEditorScreen) ? editorState.canvasZoom : 1.0
        x: (root.isEditMode && editorState && root.isActiveEditorScreen) ? editorState.canvasPanX : 0
        y: (root.isEditMode && editorState && root.isActiveEditorScreen) ? editorState.canvasPanY : 0

        // ─────────────────────────────────────────────────────────────────────────
        // CAPA 0: FONDO DE PANTALLA CON PARALLAX Y ESCALADO ORIGINAL (RECORTADO AL ESPACIO DE PANTALLA)
        // ─────────────────────────────────────────────────────────────────────────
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

            Image {
                id: wallpaper
                source: root.monitorWallpaperPath
                fillMode: Image.PreserveAspectCrop
                smooth: true
                asynchronous: true
                cache: true
                sourceSize.width: Math.round(root.sWidth * (root.effectiveParallaxEnabled ? 1.5 : 1.1) * (root.zoomPercent > 100 ? root.zoomPercent / 100 : 1.0))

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
                onStatusChanged: {
                    var stName = status === Image.Ready ? "Ready" : (status === Image.Loading ? "Loading" : (status === Image.Error ? "Error" : "Null"))
                    LockBenchmark.log("Wallpaper:" + (root.screenName || "default"), "Status changed: " + stName + (status === Image.Ready ? (" (" + implicitWidth + "x" + implicitHeight + ") - Pos: (x=" + Math.round(x) + ", y=" + Math.round(y) + ")") : ""))
                    _checkReadyForAnim()
                }
                Component.onCompleted: _checkReadyForAnim()
                Connections {
                    target: root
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

    // ─────────────────────────────────────────────────────────────────────────
    // FONDOS DE OTRAS PANTALLAS EN VISTA MUNDIAL (WORLD VIEWPORT)
    // ─────────────────────────────────────────────────────────────────────────
    Repeater {
        id: secondaryScreensRepeater
        model: (root.isEditMode && root.isActiveEditorScreen && Quickshell.screens && Quickshell.screens.length > 1)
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
                anchors.fill: parent
                source: {
                    if (!secArtboard.visible) return ""
                    var sName = secArtboard.modelData ? secArtboard.modelData.name : ""
                    var p = (sName && typeof WallpaperConfig !== "undefined") ? (WallpaperConfig.getWallpaperForMonitor(sName) || "") : ""
                    if (!p || p === "") p = root.monitorWallpaperPath
                    return (p.indexOf("://") === -1 && p.indexOf("/") === 0) ? ("file://" + p) : p
                }
                fillMode: Image.PreserveAspectCrop
                smooth: true
            }

            // Tinte de contraste sutil para el artboard
            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0.04, 0.04, 0.08, 0.20)
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // CAPAS DE ELEMENTOS (MULTI-OBJETOS DINÁMICOS - CAPA Z: 1)
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        id: objectsLayer
        anchors.fill: parent
        z: 1
        opacity: (root.isEditMode || !Theme.animationsEnabled) ? 1.0 : (root._elementsReady ? 1.0 : 0.0)

        Behavior on opacity {
            enabled: Theme.animationsEnabled && !root.isEditMode
            NumberAnimation {
                duration: 250
                easing.type: Easing.OutCubic
                onRunningChanged: {
                    if (!running && objectsLayer.opacity >= 0.99) {
                        LockBenchmark.log("ObjectsLayer:" + (root.screenName || "default"), "Elements fade-in completed (opacity: 1.0) - Lockscreen fully ready")
                    }
                }
            }
        }

        Component {
            id: maskStencilComp

            Item {
                id: stencilItem
                required property var modelData

                readonly property bool isMaskSelected: editorState ? (editorState.selectedObjectId === modelData.id) : false

                readonly property real sW: root.sWidth
                readonly property real sH: root.sHeight

                readonly property bool pFollow: isMaskSelected ? editorState.parallaxFollow : (modelData.parallaxFollow ?? false)
                readonly property real pFactor: isMaskSelected ? editorState.parallaxFactor : (modelData.parallaxFactor ?? 1.0)
                readonly property bool pActive: pFollow && editorState

                readonly property real wZoom: (wallpaper._imgW > 0 && wallpaper._minScale > 0) ? (wallpaper.width / (wallpaper._imgW * wallpaper._minScale)) : 1.0
                readonly property real wParX: wallpaper.x - wallpaper._centerX
                readonly property real wParY: wallpaper.y - wallpaper._centerY

                readonly property real pScale: pActive ? (1.0 + (wZoom - 1.0) * pFactor) : 1.0

                readonly property real bW: isMaskSelected ? editorState.baseWidth : (modelData.baseWidth ?? 240)
                readonly property real bH: isMaskSelected ? editorState.baseHeight : (modelData.baseHeight ?? 160)
                readonly property real sX: isMaskSelected ? editorState.scaleX : (modelData.scaleX ?? 1.0)
                readonly property real sY: isMaskSelected ? editorState.scaleY : (modelData.scaleY ?? 1.0)
                readonly property real uS: isMaskSelected ? editorState.uniformScale : (modelData.uniformScale ?? 1.0)

                readonly property real cW: Math.max(10, bW * sX * uS * pScale)
                readonly property real cH: Math.max(10, bH * sY * uS * pScale)

                readonly property real bPosX: isMaskSelected ? editorState.posX : ((modelData.posX_ratio ?? 0.5) * sW)
                readonly property real bPosY: isMaskSelected ? editorState.posY : ((modelData.posY_ratio ?? 0.5) * sH)

                readonly property real zoomOffsetX: (bPosX - sW / 2) * (wZoom - 1.0)
                readonly property real zoomOffsetY: (bPosY - sH / 2) * (wZoom - 1.0)

                readonly property real effParX: pActive ? ((wParX + zoomOffsetX) * pFactor) : 0
                readonly property real effParY: pActive ? ((wParY + zoomOffsetY) * pFactor) : 0

                readonly property real oPosX: bPosX + effParX
                readonly property real oPosY: bPosY + effParY

                readonly property bool isWpMask: modelData.type === "wallpaper_mask"

                x: isWpMask ? Math.round(wallpaper.x) : Math.round(oPosX - cW / 2)
                y: isWpMask ? Math.round(wallpaper.y) : Math.round(oPosY - cH / 2)
                width: isWpMask ? Math.round(wallpaper.width) : cW
                height: isWpMask ? Math.round(wallpaper.height) : cH
                rotation: isWpMask ? 0.0 : (isMaskSelected ? editorState.rotation : (modelData.rotation ?? 0.0))
                transformOrigin: Item.Center
                opacity: isWpMask ? 1.0 : (isMaskSelected ? editorState.elementOpacity : (modelData.elementOpacity ?? 1.0))

                function getAncestorPersp() {
                    var px = 0.0
                    var py = 0.0
                    var dist = 800.0
                    var hasDist = false
                    var curGid = modelData ? modelData.groupId : null
                    while (curGid && editorState) {
                        var g = editorState.getObjectById(curGid)
                        if (!g) break
                        var isSel = editorState.selectedObjectId === g.id
                        px += isSel ? (editorState.perspectiveX ?? 0.0) : (g.perspectiveX ?? 0.0)
                        py += isSel ? (editorState.perspectiveY ?? 0.0) : (g.perspectiveY ?? 0.0)
                        if (!hasDist) {
                            dist = isSel ? (editorState.perspectiveDistance ?? 800.0) : (g.perspectiveDistance ?? 800.0)
                            hasDist = true
                        }
                        curGid = g.groupId
                    }
                    return { px: px, py: py, dist: dist }
                }
                readonly property var ancestorPersp: getAncestorPersp()
                readonly property real objPerspX: (isMaskSelected ? editorState.perspectiveX : (modelData.perspectiveX ?? 0.0)) + ancestorPersp.px
                readonly property real objPerspY: (isMaskSelected ? editorState.perspectiveY : (modelData.perspectiveY ?? 0.0)) + ancestorPersp.py
                readonly property real objPerspDist: (modelData && modelData.groupId) ? ancestorPersp.dist : (isMaskSelected ? editorState.perspectiveDistance : (modelData.perspectiveDistance ?? 800.0))

                transform: isWpMask ? null : wpPerspTransform
                PerspectiveTransform {
                    id: wpPerspTransform
                    originX: stencilItem.width / 2
                    originY: stencilItem.height / 2
                    perspX: stencilItem.objPerspX
                    perspY: stencilItem.objPerspY
                    focalDistance: stencilItem.objPerspDist
                }

                // Imagen de Máscara de Wallpaper (rembg)
                Image {
                    anchors.fill: parent
                    visible: stencilItem.isWpMask
                    fillMode: Image.PreserveAspectCrop
                    smooth: true
                    asynchronous: true
                    cache: true
                    source: {
                        if (!stencilItem.isWpMask) return ""
                        if (root.activeMaskPath !== "" && stencilItem.modelData.id === (root._activeWpMaskObj ? root._activeWpMaskObj.id : "")) {
                            return "file://" + root.activeMaskPath
                        }
                        var mName = stencilItem.modelData.maskModelName || (typeof WallpaperMaskService !== "undefined" ? WallpaperMaskService.defaultModel : "birefnet-general")
                        var inv = stencilItem.modelData.invertMask ?? false
                        var chokeVal = (stencilItem.modelData.maskChoke !== undefined && stencilItem.modelData.maskChoke !== null) ? stencilItem.modelData.maskChoke : 1.5
                        var p = (typeof WallpaperMaskService !== "undefined") ? WallpaperMaskService.getMaskPath(root.monitorWallpaperPath, mName, inv, chokeVal) : ""
                        return p !== "" ? ("file://" + p) : ""
                    }
                }

                Component.onCompleted: {
                    if (stencilItem.isWpMask && typeof WallpaperMaskService !== "undefined") {
                        var mName = stencilItem.modelData.maskModelName || WallpaperMaskService.defaultModel
                        var inv = stencilItem.modelData.invertMask ?? false
                        var chokeVal = (stencilItem.modelData.maskChoke !== undefined && stencilItem.modelData.maskChoke !== null) ? stencilItem.modelData.maskChoke : 1.5
                        WallpaperMaskService.ensureMask(root.monitorWallpaperPath, mName, inv, chokeVal)
                    }
                }

                readonly property string sType: isMaskSelected ? editorState.shapeType : (modelData.shapeType ?? "rectangle")
                readonly property bool radIndep: isMaskSelected ? editorState.radiusIndependent : (modelData.radiusIndependent ?? false)
                readonly property real radUni: isMaskSelected ? editorState.radiusUniform : (modelData.radiusUniform ?? 16.0)
                readonly property real radTL: isMaskSelected ? editorState.radiusTopLeft : (modelData.radiusTopLeft ?? radUni)
                readonly property real radTR: isMaskSelected ? editorState.radiusTopRight : (modelData.radiusTopRight ?? radUni)
                readonly property real radBR: isMaskSelected ? editorState.radiusBottomRight : (modelData.radiusBottomRight ?? radUni)
                readonly property real radBL: isMaskSelected ? editorState.radiusBottomLeft : (modelData.radiusBottomLeft ?? radUni)

                readonly property int polySides: isMaskSelected ? editorState.polygonSides : (modelData.polygonSides ?? 3)
                readonly property real polyRadius: isMaskSelected ? editorState.polygonRadius : (modelData.polygonRadius ?? 0.0)
                readonly property real cStart: isMaskSelected ? editorState.circleStart : (modelData.circleStart ?? 0.0)
                readonly property real cSweep: isMaskSelected ? editorState.circleSweep : (modelData.circleSweep ?? 360.0)
                readonly property real cRatio: isMaskSelected ? editorState.circleRatio : (modelData.circleRatio ?? 0.0)
                readonly property int sPoints: isMaskSelected ? editorState.starPoints : (modelData.starPoints ?? 5)
                readonly property real sRatio: isMaskSelected ? editorState.starRatio : (modelData.starRatio ?? 0.382)
                readonly property real sRadius: isMaskSelected ? editorState.starRadius : (modelData.starRadius ?? 0.0)

                // Rectangle (Unified Radius)
                Rectangle {
                    anchors.fill: parent
                    visible: !stencilItem.isWpMask && stencilItem.sType === "rectangle" && !stencilItem.radIndep
                    color: "#ffffff"
                    radius: stencilItem.radUni
                }

                // Rectangle (Independent Radius)
                Shape {
                    anchors.fill: parent
                    visible: !stencilItem.isWpMask && stencilItem.sType === "rectangle" && stencilItem.radIndep

                    ShapePath {
                        fillColor: "#ffffff"
                        strokeColor: "transparent"
                        strokeWidth: 0

                        startX: stencilItem.radTL; startY: 0
                        PathLine { x: stencilItem.width - stencilItem.radTR; y: 0 }
                        PathArc {
                            x: stencilItem.width; y: stencilItem.radTR
                            radiusX: stencilItem.radTR; radiusY: stencilItem.radTR
                        }
                        PathLine { x: stencilItem.width; y: stencilItem.height - stencilItem.radBR }
                        PathArc {
                            x: stencilItem.width - stencilItem.radBR; y: stencilItem.height
                            radiusX: stencilItem.radBR; radiusY: stencilItem.radBR
                        }
                        PathLine { x: stencilItem.radBL; y: stencilItem.height }
                        PathArc {
                            x: 0; y: stencilItem.height - stencilItem.radBL
                            radiusX: stencilItem.radBL; radiusY: stencilItem.radBL
                        }
                        PathLine { x: 0; y: stencilItem.radTL }
                        PathArc {
                            x: stencilItem.radTL; y: 0
                            radiusX: stencilItem.radTL; radiusY: stencilItem.radTL
                        }
                    }
                }

                // Circle / Ellipse / Arc
                Shape {
                    id: stencilCircle
                    anchors.fill: parent
                    visible: stencilItem.sType === "circle"

                    ShapePath {
                        fillColor: "#ffffff"
                        strokeColor: "transparent"
                        strokeWidth: 0

                        PathSvg {
                            path: ShapeGeometryUtils.getCircleArcSvg(stencilCircle.width, stencilCircle.height, stencilItem.cStart, stencilItem.cSweep, stencilItem.cRatio, 0)
                        }
                    }
                }

                // Triangle / Polygon
                Shape {
                    id: stencilTri
                    anchors.fill: parent
                    visible: stencilItem.sType === "triangle" || stencilItem.sType === "polygon"

                    ShapePath {
                        fillColor: "#ffffff"
                        strokeColor: "transparent"
                        strokeWidth: 0
                        joinStyle: ShapePath.RoundJoin
                        capStyle: ShapePath.RoundCap

                        PathSvg {
                            path: ShapeGeometryUtils.getPolygonSvg(stencilTri.width, stencilTri.height, stencilItem.polySides, stencilItem.polyRadius, 0)
                        }
                    }
                }

                // Star
                Shape {
                    id: stencilStar
                    anchors.fill: parent
                    visible: stencilItem.sType === "star"

                    ShapePath {
                        fillColor: "#ffffff"
                        strokeColor: "transparent"
                        strokeWidth: 0
                        joinStyle: ShapePath.RoundJoin
                        capStyle: ShapePath.RoundCap

                        PathSvg {
                            path: ShapeGeometryUtils.getStarSvg(stencilStar.width, stencilStar.height, stencilItem.sPoints, stencilItem.sRatio, stencilItem.sRadius, 0)
                        }
                    }
                }
            }
        }

        Repeater {
            id: objectsRepeater
            model: editorState.objects

            delegate: Item {
                id: itemContainer
                required property var modelData
                required property int index
                readonly property var objScreen: root.getScreenForObject(modelData)
                readonly property bool isCustomScreen: root.isEditMode && root.isActiveEditorScreen && objScreen && root.screen && objScreen !== root.screen
                x: isCustomScreen ? (objScreen.x - root.screen.x) : 0
                y: isCustomScreen ? (objScreen.y - root.screen.y) : 0
                width: (isCustomScreen && objScreen.width > 0) ? objScreen.width : root.sWidth
                height: (isCustomScreen && objScreen.height > 0) ? objScreen.height : root.sHeight

                Component.onCompleted: {
                    LockBenchmark.log("Widget:" + (root.screenName || "default"), "Loaded #" + (index + 1) + " [" + modelData.type + "] id: '" + modelData.id + "'" + (modelData.name ? (" ('" + modelData.name + "')") : "") + " (z: " + (modelData.zIndex ?? (index + 1)) + ")")
                }

                readonly property var maskTargetObjs: {
                    if (!modelData.isMask) return []
                    var targets = modelData.maskTargetIds || (modelData.maskTargetId ? [modelData.maskTargetId] : [])
                    if (!targets || targets.length === 0 || !editorState || !editorState.objects) return []
                    var allTargetIds = {}
                    for (var t = 0; t < targets.length; t++) {
                        allTargetIds[targets[t]] = true
                    }
                    var expanded = true
                    while (expanded) {
                        expanded = false
                        for (var k = 0; k < editorState.objects.length; k++) {
                            var cand = editorState.objects[k]
                            if (cand.groupId && allTargetIds[cand.groupId] && !allTargetIds[cand.id]) {
                                allTargetIds[cand.id] = true
                                expanded = true
                            }
                        }
                    }
                    var res = []
                    for (var i = 0; i < editorState.objects.length; i++) {
                        if (allTargetIds[editorState.objects[i].id]) {
                            res.push(editorState.objects[i])
                        }
                    }
                    return res
                }

                // Si es máscara, se renderiza justo por encima del elemento objetivo visual con mayor zIndex
                z: {
                    var baseZ = modelData.zIndex ?? (index + 1)
                    if (modelData.isMask && maskTargetObjs.length > 0) {
                        var maxTargetZ = 0
                        for (var t = 0; t < maskTargetObjs.length; t++) {
                            // Los grupos son contenedores lógicos invisibles; solo los objetos visuales definen la profundidad
                            if (WidgetRegistry.isGroup(maskTargetObjs[t].type)) continue
                            var tz = maskTargetObjs[t].zIndex ?? 1
                            if (tz > maxTargetZ) maxTargetZ = tz
                        }
                        if (maxTargetZ > 0) {
                            return maxTargetZ + 0.05
                        }
                    }
                    return baseZ + (shouldDisableMaskForLimit ? 100.0 : 0.0)
                }

                // Si pertenece a un grupo, calcular la opacidad y propiedades heredadas de todos los grupos ancestros
                function getEffectiveGroupOpacity(startGroupId) {
                    var mult = 1.0
                    var curGid = startGroupId
                    while (curGid && root.editorState) {
                        var grp = root.editorState.getObjectById(curGid)
                        if (!grp) break
                        var isSel = root.editorState.selectedObjectId === grp.id
                        var op = isSel ? (root.editorState.elementOpacity ?? 1.0) : (grp.elementOpacity ?? 1.0)
                        mult *= op
                        curGid = grp.groupId
                    }
                    return mult
                }
                readonly property real parentGroupOpacity: (modelData && modelData.groupId)
                    ? getEffectiveGroupOpacity(modelData.groupId)
                    : 1.0

                // Visibilidad reactiva filtrada por monitor destino y regla de foco
                readonly property bool isTargetVisible: {
                    var _a = root.isActiveScreen
                    var _b = (root.editorState && root.editorState.objects) ? root.editorState.objects : null
                    return root.isObjectVisibleForScreen(modelData)
                }

                // Transición suave (fade de opacidad al aparecer/desaparecer por regla de foco o visibilidad)
                property real visibleFade: isTargetVisible ? 1.0 : 0.0
                Behavior on visibleFade {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
                }

                opacity: visibleFade * parentGroupOpacity
                visible: isTargetVisible || visibleFade > 0.005
                enabled: isTargetVisible

                // Máscaras activas que recortan a este objeto (por ID propio o por cualquier ID de grupo ancestro)
                readonly property var activeMasks: {
                    var list = []
                    if (!editorState || !editorState.objects || !itemContainer.modelData) return list
                    var myId = itemContainer.modelData.id
                    var ancestorIds = {}
                    var curGid = itemContainer.modelData.groupId
                    while (curGid && root.editorState) {
                        ancestorIds[curGid] = true
                        var g = root.editorState.getObjectById(curGid)
                        curGid = g ? g.groupId : null
                    }
                    for (var i = 0; i < editorState.objects.length; i++) {
                        var o = editorState.objects[i]
                        if (o.isMask === true && o.visible !== false) {
                            var targets = o.maskTargetIds || (o.maskTargetId ? [o.maskTargetId] : [])
                            var matched = false
                            if (targets.indexOf(myId) !== -1) {
                                matched = true
                            } else {
                                for (var t = 0; t < targets.length; t++) {
                                    if (ancestorIds[targets[t]]) {
                                        matched = true
                                        break
                                    }
                                }
                            }
                            if (matched) {
                                list.push(o)
                            }
                        }
                    }
                    return list
                }
                readonly property bool hasActiveMask: activeMasks.length > 0

                // Modo de recorte de profundidad ("normal" vs "limit_50"), heredable de grupos ancestros
                readonly property string depthCutoutMode: {
                    if (editorState && editorState.selectedObjectId === itemContainer.modelData.id) {
                        return editorState.depthCutoutMode || "normal"
                    }
                    if (itemContainer.modelData.depthCutoutMode && itemContainer.modelData.depthCutoutMode !== "normal") {
                        return itemContainer.modelData.depthCutoutMode
                    }
                    var curGid = itemContainer.modelData.groupId
                    while (curGid && root.editorState) {
                        var isSel = root.editorState.selectedObjectId === curGid
                        var g = root.editorState.getObjectById(curGid)
                        var gMode = isSel ? root.editorState.depthCutoutMode : (g ? g.depthCutoutMode : "normal")
                        if (gMode && gMode !== "normal") return gMode
                        curGid = g ? g.groupId : null
                    }
                    return itemContainer.modelData.depthCutoutMode || "normal"
                }

                // Umbral porcentual de oclusión (normalizado 0.05 a 0.95), heredable de grupos ancestros
                readonly property real depthCutoutThreshold: {
                    if (editorState && editorState.selectedObjectId === itemContainer.modelData.id) {
                        return (editorState.depthCutoutThreshold !== undefined ? editorState.depthCutoutThreshold : 50) / 100.0
                    }
                    if (itemContainer.modelData.depthCutoutThreshold !== undefined && itemContainer.modelData.depthCutoutMode && itemContainer.modelData.depthCutoutMode !== "normal") {
                        return itemContainer.modelData.depthCutoutThreshold / 100.0
                    }
                    var curGid = itemContainer.modelData.groupId
                    while (curGid && root.editorState) {
                        var isSel = root.editorState.selectedObjectId === curGid
                        var g = root.editorState.getObjectById(curGid)
                        var gThresh = isSel ? root.editorState.depthCutoutThreshold : (g ? g.depthCutoutThreshold : undefined)
                        if (gThresh !== undefined) return gThresh / 100.0
                        curGid = g ? g.groupId : null
                    }
                    return (itemContainer.modelData.depthCutoutThreshold !== undefined ? itemContainer.modelData.depthCutoutThreshold : 50) / 100.0
                }

                readonly property var activeWallpaperMask: {
                    for (var m = 0; m < activeMasks.length; m++) {
                        if (activeMasks[m].type === "wallpaper_mask") {
                            return activeMasks[m]
                        }
                    }
                    return null
                }

                readonly property real elemCenterX: {
                    if (itemLoader.item && itemLoader.item.objPosX !== undefined) return itemLoader.item.objPosX
                    var sW = root.sWidth
                    return (itemContainer.modelData.posX_ratio ?? 0.5) * sW
                }
                readonly property real elemCenterY: {
                    if (itemLoader.item && itemLoader.item.objPosY !== undefined) return itemLoader.item.objPosY
                    var sH = root.sHeight
                    return (itemContainer.modelData.posY_ratio ?? 0.5) * sH
                }
                readonly property real elemWidth: {
                    if (itemLoader.item && itemLoader.item.contentW !== undefined) return itemLoader.item.contentW
                    var bw = itemContainer.modelData.activeContentWidth || itemContainer.modelData.baseWidth || 200
                    var sx = (itemContainer.modelData.scaleX || 1.0) * (itemContainer.modelData.uniformScale || 1.0)
                    return Math.max(10, bw * sx)
                }
                readonly property real elemHeight: {
                    if (itemLoader.item && itemLoader.item.contentH !== undefined) return itemLoader.item.contentH
                    var bh = itemContainer.modelData.activeContentHeight || itemContainer.modelData.baseHeight || 100
                    var sy = (itemContainer.modelData.scaleY || 1.0) * (itemContainer.modelData.uniformScale || 1.0)
                    return Math.max(10, bh * sy)
                }

                readonly property real occlusionRatio: {
                    if (!activeWallpaperMask || typeof WallpaperMaskService === "undefined" || wallpaper.width <= 0 || wallpaper.height <= 0) return 0.0
                    var mName = activeWallpaperMask.maskModelName || WallpaperMaskService.defaultModel
                    var inv = activeWallpaperMask.invertMask ?? false
                    var chokeVal = (activeWallpaperMask.maskChoke !== undefined && activeWallpaperMask.maskChoke !== null) ? activeWallpaperMask.maskChoke : 1.5
                    var p = WallpaperMaskService.getMaskPath(root.monitorWallpaperPath, mName, inv, chokeVal)
                    if (!p || p === "") return 0.0

                    var left = elemCenterX - elemWidth / 2
                    var right = elemCenterX + elemWidth / 2
                    var top = elemCenterY - elemHeight / 2
                    var bottom = elemCenterY + elemHeight / 2

                    var u0 = (left - wallpaper.x) / wallpaper.width
                    var u1 = (right - wallpaper.x) / wallpaper.width
                    var v0 = (top - wallpaper.y) / wallpaper.height
                    var v1 = (bottom - wallpaper.y) / wallpaper.height

                    return WallpaperMaskService.getOcclusionRatio(p, u0, v0, u1, v1)
                }

                // Histéresis de 1% alrededor del umbral configurado para evitar parpadeos
                property bool _overLimitState: false
                readonly property bool isOccludedOverLimit: {
                    var th = depthCutoutThreshold
                    if (occlusionRatio > th + 0.005) return true
                    if (occlusionRatio < th - 0.005) return false
                    return _overLimitState
                }
                onIsOccludedOverLimitChanged: {
                    _overLimitState = isOccludedOverLimit
                }

                readonly property bool shouldDisableMaskForLimit: (depthCutoutMode === "limit_50" && isOccludedOverLimit && activeWallpaperMask !== null)

                readonly property var effectiveMasks: {
                    if (!shouldDisableMaskForLimit) return activeMasks
                    var list = []
                    for (var i = 0; i < activeMasks.length; i++) {
                        if (activeMasks[i].type !== "wallpaper_mask") {
                            list.push(activeMasks[i])
                        }
                    }
                    return list
                }
                readonly property bool isMaskEffectivelyActive: effectiveMasks.length > 0

                // Contenedor del stencil de recorte (solo se activa cuando hay máscaras que afectan a este objeto)
                Item {
                    id: maskStencilContainer
                    anchors.fill: parent
                    visible: false
                    layer.enabled: itemContainer.isMaskEffectivelyActive
                    layer.smooth: true

                    Repeater {
                        model: itemContainer.effectiveMasks
                        delegate: maskStencilComp
                    }
                }

                Loader {
                    id: itemLoader
                    anchors.fill: parent
                    active: itemContainer.visible && !WidgetRegistry.isGroup(itemContainer.modelData.type)
                    layer.enabled: itemContainer.isMaskEffectivelyActive
                    layer.smooth: true
                    layer.effect: MultiEffect {
                        maskSource: maskStencilContainer
                        maskEnabled: true
                        maskInverted: true
                        maskThresholdMin: 0.35
                        maskSpreadAtMin: 0.15
                    }
                    sourceComponent: {
                        var t = itemContainer.modelData.type
                        if (WidgetRegistry.isGroup(t)) return null
                        if (WidgetRegistry.isWallpaperMask(t)) return wallpaperMaskComp
                        if (WidgetRegistry.isShape(t)) return shapeComp
                        if (WidgetRegistry.isBattery(t)) return batteryComp
                        if (WidgetRegistry.isMedia(t)) return mediaComp
                        if (WidgetRegistry.isPasswordInput(t)) return passwordInputComp
                        if (WidgetRegistry.isPasswordSubmit(t)) return passwordSubmitComp
                        if (WidgetRegistry.isPowerButton(t)) return powerButtonComp
                        return clockComp
                    }
                }

                Component {
                    id: wallpaperMaskComp
                    Item {
                        id: wpMaskItem
                        anchors.fill: parent
                        clip: true

                        // Capa de recorte en color (se renderiza cuando NO está en modo edición y tiene objetivos)
                        Image {
                            id: cutoutLayer
                            visible: !root.isEditMode && itemContainer.maskTargetObjs.length > 0
                            x: Math.round(wallpaper.x)
                            y: Math.round(wallpaper.y)
                            width: Math.round(wallpaper.width)
                            height: Math.round(wallpaper.height)
                            fillMode: Image.PreserveAspectCrop
                            smooth: true
                            asynchronous: true
                            cache: true
                            source: {
                                if (root.isEditMode) return ""
                                if (root.activeMaskPath !== "" && itemContainer.modelData.id === (root._activeWpMaskObj ? root._activeWpMaskObj.id : "")) {
                                    return "file://" + root.activeMaskPath
                                }
                                var mName = itemContainer.modelData.maskModelName || (typeof WallpaperMaskService !== "undefined" ? WallpaperMaskService.defaultModel : "birefnet-general")
                                var inv = itemContainer.modelData.invertMask ?? false
                                var chokeVal = (itemContainer.modelData.maskChoke !== undefined && itemContainer.modelData.maskChoke !== null) ? itemContainer.modelData.maskChoke : 1.5
                                var p = (typeof WallpaperMaskService !== "undefined") ? WallpaperMaskService.getMaskPath(root.monitorWallpaperPath, mName, inv, chokeVal) : ""
                                return p !== "" ? ("file://" + p) : ""
                            }
                        }

                        Component.onCompleted: {
                            if (typeof WallpaperMaskService !== "undefined") {
                                var mName = itemContainer.modelData.maskModelName || WallpaperMaskService.defaultModel
                                var inv = itemContainer.modelData.invertMask ?? false
                                var chokeVal = (itemContainer.modelData.maskChoke !== undefined && itemContainer.modelData.maskChoke !== null) ? itemContainer.modelData.maskChoke : 1.5
                                WallpaperMaskService.ensureMask(root.monitorWallpaperPath, mName, inv, chokeVal)
                            }
                        }

                        // Indicador visual en modo edición cuando está seleccionado
                        Rectangle {
                            visible: root.isEditMode && editorState && editorState.selectedObjectId === itemContainer.modelData.id
                            anchors.centerIn: parent
                            width: 250
                            height: 52
                            radius: 12
                            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.90)
                            border.color: Theme.warning
                            border.width: 1.5

                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 10

                                Image {
                                    width: 20
                                    height: 20
                                    source: Theme.iconsPath + "wallpaper.svg"
                                    sourceSize: Qt.size(20, 20)
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: Theme.warning
                                    }
                                }

                                ColumnLayout {
                                    spacing: 2
                                    Text {
                                        text: itemContainer.modelData.name || "Recorte de Fondo"
                                        color: Theme.text
                                        font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                                    }
                                    Text {
                                        text: (itemContainer.modelData.invertMask ? "Fondo Invertido" : "Sujeto") + " • " + (itemContainer.modelData.maskModelName || "birefnet-general")
                                        color: Theme.warning
                                        font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                    }
                                }
                            }
                        }
                    }
                }

                Component {
                    id: shapeComp
                    EditableShape {
                        screen: root.screen
                        shapeData: itemContainer.modelData
                        stateRef: editorState
                        wallpaperItem: wallpaper
                        wallpaperPath: root.monitorWallpaperPath
                        screenWidth: itemContainer.width
                        screenHeight: itemContainer.height
                        monitorScaleFactor: root.monitorScaleFactor
                        wallpaperParallaxX: wallpaper.x - wallpaper._centerX
                        wallpaperParallaxY: wallpaper.y - wallpaper._centerY
                        wallpaperZoomFactor: (wallpaper._imgW > 0 && wallpaper._minScale > 0) ? (wallpaper.width / (wallpaper._imgW * wallpaper._minScale)) : 1.0
                        parallaxEnabled: root.effectiveParallaxEnabled
                        isEditMode: root.isEditMode
                    }
                }

                Component {
                    id: batteryComp
                    EditableBattery {
                        screen: root.screen
                        batteryData: itemContainer.modelData
                        stateRef: editorState
                        wallpaperItem: wallpaper
                        wallpaperPath: root.monitorWallpaperPath
                        screenWidth: itemContainer.width
                        screenHeight: itemContainer.height
                        monitorScaleFactor: root.monitorScaleFactor
                        wallpaperParallaxX: wallpaper.x - wallpaper._centerX
                        wallpaperParallaxY: wallpaper.y - wallpaper._centerY
                        wallpaperZoomFactor: (wallpaper._imgW > 0 && wallpaper._minScale > 0) ? (wallpaper.width / (wallpaper._imgW * wallpaper._minScale)) : 1.0
                        parallaxEnabled: root.effectiveParallaxEnabled
                        isEditMode: root.isEditMode
                    }
                }

                Component {
                    id: mediaComp
                    EditableMedia {
                        screen: root.screen
                        mediaData: itemContainer.modelData
                        stateRef: editorState
                        wallpaperItem: wallpaper
                        wallpaperPath: root.monitorWallpaperPath
                        screenWidth: itemContainer.width
                        screenHeight: itemContainer.height
                        monitorScaleFactor: root.monitorScaleFactor
                        wallpaperParallaxX: wallpaper.x - wallpaper._centerX
                        wallpaperParallaxY: wallpaper.y - wallpaper._centerY
                        wallpaperZoomFactor: (wallpaper._imgW > 0 && wallpaper._minScale > 0) ? (wallpaper.width / (wallpaper._imgW * wallpaper._minScale)) : 1.0
                        parallaxEnabled: root.effectiveParallaxEnabled
                        isEditMode: root.isEditMode
                    }
                }

                Component {
                    id: clockComp
                    EditableClock {
                        screen: root.screen
                        clockData: itemContainer.modelData
                        stateRef: editorState
                        wallpaperItem: wallpaper
                        wallpaperPath: root.monitorWallpaperPath
                        screenWidth: itemContainer.width
                        screenHeight: itemContainer.height
                        monitorScaleFactor: root.monitorScaleFactor
                        wallpaperParallaxX: wallpaper.x - wallpaper._centerX
                        wallpaperParallaxY: wallpaper.y - wallpaper._centerY
                        wallpaperZoomFactor: (wallpaper._imgW > 0 && wallpaper._minScale > 0) ? (wallpaper.width / (wallpaper._imgW * wallpaper._minScale)) : 1.0
                        parallaxEnabled: root.effectiveParallaxEnabled
                        isEditMode: root.isEditMode
                    }
                }

                Component {
                    id: passwordInputComp
                    EditablePasswordInput {
                        screen: root.screen
                        context: root.context
                        passwordData: itemContainer.modelData
                        stateRef: editorState
                        wallpaperItem: wallpaper
                        wallpaperPath: root.monitorWallpaperPath
                        screenWidth: itemContainer.width
                        screenHeight: itemContainer.height
                        monitorScaleFactor: root.monitorScaleFactor
                        wallpaperParallaxX: wallpaper.x - wallpaper._centerX
                        wallpaperParallaxY: wallpaper.y - wallpaper._centerY
                        wallpaperZoomFactor: (wallpaper._imgW > 0 && wallpaper._minScale > 0) ? (wallpaper.width / (wallpaper._imgW * wallpaper._minScale)) : 1.0
                        parallaxEnabled: root.effectiveParallaxEnabled
                        isEditMode: root.isEditMode
                        onInputClicked: {
                            if (!root.isEditMode) {
                                hiddenPasswordInput.forceActiveFocus()
                            }
                        }
                    }
                }

                Component {
                    id: passwordSubmitComp
                    EditablePasswordSubmit {
                        screen: root.screen
                        context: root.context
                        submitData: itemContainer.modelData
                        stateRef: editorState
                        wallpaperItem: wallpaper
                        wallpaperPath: root.monitorWallpaperPath
                        screenWidth: itemContainer.width
                        screenHeight: itemContainer.height
                        monitorScaleFactor: root.monitorScaleFactor
                        wallpaperParallaxX: wallpaper.x - wallpaper._centerX
                        wallpaperParallaxY: wallpaper.y - wallpaper._centerY
                        wallpaperZoomFactor: (wallpaper._imgW > 0 && wallpaper._minScale > 0) ? (wallpaper.width / (wallpaper._imgW * wallpaper._minScale)) : 1.0
                        parallaxEnabled: root.effectiveParallaxEnabled
                        isEditMode: root.isEditMode
                        onSubmitClicked: {
                            if (!root.isEditMode && root.context) {
                                root.context.tryUnlock()
                            }
                        }
                    }
                }

                Component {
                    id: powerButtonComp
                    EditablePowerButton {
                        screen: root.screen
                        context: root.context
                        buttonData: itemContainer.modelData
                        stateRef: editorState
                        wallpaperItem: wallpaper
                        wallpaperPath: root.monitorWallpaperPath
                        screenWidth: itemContainer.width
                        screenHeight: itemContainer.height
                        monitorScaleFactor: root.monitorScaleFactor
                        wallpaperParallaxX: wallpaper.x - wallpaper._centerX
                        wallpaperParallaxY: wallpaper.y - wallpaper._centerY
                        wallpaperZoomFactor: (wallpaper._imgW > 0 && wallpaper._minScale > 0) ? (wallpaper.width / (wallpaper._imgW * wallpaper._minScale)) : 1.0
                        parallaxEnabled: root.effectiveParallaxEnabled
                        isEditMode: root.isEditMode
                        onActionTriggered: act => {
                            if (!root.isEditMode && root.context) {
                                hiddenPasswordInput.forceActiveFocus()
                            }
                        }
                    }
                }
            }
        }
    }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // SUITE DEL EDITOR VISUAL (SUPERIOR Z: 1000 - SIEMPRE POR ENCIMA DE OBJETOS)
    // ─────────────────────────────────────────────────────────────────────────
    Loader {
        id: editorLoader
        anchors.fill: parent
        active: root.isEditMode
        z: 1000
        source: root.isEditMode ? Qt.resolvedUrl("editor/EditorOverlay.qml") : ""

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
        acceptedModifiers: Qt.KeyboardModifierMask
        onWheel: event => {
            if (!editorState) return

            var deltaY = event.angleDelta ? event.angleDelta.y : 0
            var deltaX = event.angleDelta ? event.angleDelta.x : 0
            if (deltaY === 0 && deltaX === 0) return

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

    // ─────────────────────────────────────────────────────────────────────────
    // CAPTURA DE TECLADO / CONTRASEÑA
    // ─────────────────────────────────────────────────────────────────────────
    TextInput {
        id: hiddenPasswordInput
        visible: !root.isEditMode || (editorState && editorState.passwordTestingActive)
        opacity: 0
        width: 1
        height: 1
        anchors.centerIn: parent
        echoMode: TextInput.Password
        focus: visible && enabled && root.isActiveScreen
        enabled: root.context ? (!root.context.unlockInProgress && (!root.isEditMode || (editorState && editorState.passwordTestingActive))) : false

        onTextChanged: {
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
            if (event.key === Qt.Key_Escape) {
                if (root.isEditMode && editorState && editorState.passwordTestingActive) {
                    editorState.passwordTestingActive = false
                    hiddenPasswordInput.text = ""
                    if (root.context) root.context.currentText = ""
                    root.updateFocus()
                    event.accepted = true
                    return
                }
                if (root.context && root.context.pendingPowerAction !== "") {
                    root.context.cancelPendingAction()
                    hiddenPasswordInput.text = ""
                    if (root.context) root.context.currentText = ""
                    event.accepted = true
                    return
                }
                if (root.isTestMode) {
                    Qt.quit()
                } else {
                    hiddenPasswordInput.text = ""
                    if (root.context) {
                        root.context.currentText = ""
                    }
                }
                event.accepted = true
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

    // ─────────────────────────────────────────────────────────────────────────
    // CAPA DE CAPTURA PRE-LOCK (Transición suave de entrada y salida con grim)
    // ─────────────────────────────────────────────────────────────────────────
    Image {
        id: screenshotOverlay
        anchors.fill: parent
        source: (root.context && root.context._shotDone) ? root.context.getScreenshotPath(root.screenName) : ""
        fillMode: Image.PreserveAspectCrop
        smooth: true
        z: 2000
        opacity: (!root.isEditMode && source !== "" && status === Image.Ready && !root.context.isSuspendLock) ? 1.0 : 0.0
        visible: (opacity > 0 || snapFadeIn.running) && !root.isEditMode

        Timer {
            id: snapFadeTimer
            interval: 15
            repeat: false
            running: !root.isEditMode && root._elementsReady && screenshotOverlay.source !== "" && screenshotOverlay.status === Image.Ready && !root.context.isSuspendLock
            onTriggered: {
                snapFadeOut.start()
            }
        }

        NumberAnimation {
            id: snapFadeOut
            target: screenshotOverlay
            property: "opacity"
            from: 1.0
            to: 0.0
            duration: 200
            easing.type: Easing.OutCubic
            onStopped: {
                LockBenchmark.log("Screenshot:" + (root.screenName || "default"), "Pre-lock snapshot fade-out completed")
            }
        }

        Connections {
            target: root.context
            function onUnlockReady() {
                if (root.isEditMode || (root.context && root.context.isSuspendLock)) {
                    if (root.context) root.context.completeUnlock()
                    return
                }
                if (screenshotOverlay.source === "") {
                    screenshotOverlay.source = root.context.getScreenshotPath(root.screenName)
                }
                if (Theme.animationsEnabled && screenshotOverlay.source !== "") {
                    snapFadeIn.start()
                } else {
                    if (root.context) root.context.completeUnlock()
                }
            }
        }

        NumberAnimation {
            id: snapFadeIn
            target: screenshotOverlay
            property: "opacity"
            from: 0.0
            to: 1.0
            duration: 200
            easing.type: Easing.OutCubic
            onStopped: {
                if (root.context) {
                    root.context.completeUnlock()
                }
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // FEEDBACK VISUAL DE INTENTO DE DESBLOQUEO (FALLBACK SOLO SI NO HAY WIDGET PROPIO)
    // ─────────────────────────────────────────────────────────────────────────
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
