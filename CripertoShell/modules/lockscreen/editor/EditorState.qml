import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0
import ".."

Item {
    id: root

    // ── Referencia de pantalla y contenedor ─────────────────────────────────
    property var activeScreen: null
    property string activeScreenName: activeScreen ? (activeScreen.name ?? "") : ""
    property real screenWidth: activeScreen ? activeScreen.width : (Quickshell.screens && Quickshell.screens.length > 0 ? Quickshell.screens[0].width : 1920)
    property real screenHeight: activeScreen ? activeScreen.height : (Quickshell.screens && Quickshell.screens.length > 0 ? Quickshell.screens[0].height : 1080)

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

    // ── Propiedades de Selección y Filtros Multi-Pantalla ───────────────────
    property string targetScreen: "all"
    property string focusMode: "always"
    property bool responsiveScale: true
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

    // ── Rutas del Sistema de Presets ─────────────────────────────────────────
    readonly property string _configDir: {
        var xdg = Quickshell.env("XDG_CONFIG_HOME")
        if (xdg && xdg.trim() !== "") return xdg.trim()
        var home = Quickshell.env("HOME")
        if (home && home.trim() !== "") return home.trim() + "/.config"
        return "/etc/xdg"
    }
    readonly property string presetsDir: root._configDir + "/quickshell/CripertoShell/presets/lockscreens"
    readonly property string fallbackPresetsDir: root._configDir + "/quickshell/CripertoShell/modules/lockscreen/presets"
    readonly property string lockscreenConfPath: root._configDir + "/cripertoshell/lockscreen.conf"
    property var availablePresets: []
    property string initialPresetOverride: (Quickshell.env("QS_LOCK_EDIT") === "1" || Quickshell.env("LOCK_EDIT") === "1") ? (Quickshell.env("QS_LOCK_PRESET") || Quickshell.env("LOCK_PRESET") || "") : ""
    property string activePresetName: {
        if (initialPresetOverride !== "") return initialPresetOverride
        var txt = ""
        try {
            txt = lockscreenConfFile.text()
        } catch(e) {}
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

    // ── Sistema de Historial (Undo / Redo) ──────────────────────────────────
    HistoryManager {
        id: historyManager
        stateRef: root
    }

    readonly property alias canUndo: historyManager.canUndo
    readonly property alias canRedo: historyManager.canRedo
    readonly property alias undoCount: historyManager.undoCount
    readonly property alias redoCount: historyManager.redoCount
    readonly property alias lastUndoActionName: historyManager.lastUndoActionName
    readonly property alias lastRedoActionName: historyManager.lastRedoActionName
    readonly property alias isRestoringHistory: historyManager.isRestoring

    function undo() {
        if (canUndo) {
            historyManager.undo()
        } else {
            notify(I18n.t("lockscreen.editor.no_more_undo") || "No hay más acciones para deshacer", "warn")
        }
    }
    function redo() {
        if (canRedo) {
            historyManager.redo()
        } else {
            notify(I18n.t("lockscreen.editor.no_more_redo") || "No hay más acciones para rehacer", "warn")
        }
    }
    function resetHistory() { historyManager.resetHistory() }
    function beginTransaction(actionName) { historyManager.beginTransaction(actionName) }
    function endTransaction() { historyManager.endTransaction() }
    function cancelTransaction() { historyManager.cancelTransaction() }
    function commitAction(actionName) { historyManager.commitAction(actionName) }
    function pushHistorySnapshot(actionName) { historyManager.commitAction(actionName || "Modificar") }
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

    // ═════════════════════════════════════════════════════════════════════════
    // SISTEMA DE OBJETOS Y CAPAS EXTENSIBLE (CLASES / TIPOS DE WIDGETS)
    // ═════════════════════════════════════════════════════════════════════════
    property var objects: []
    onObjectsChanged: {
        LockAnimSlots.scanPreset(root.objects)
        LockEnv.scanForMediaProgress(root.objects)
    }
    property string selectedObjectId: ""
    property var selectedObjectIds: []

    // ── Context Menu State ──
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

    // ── Mask Lightbox State ──
    property bool maskLightboxVisible: false
    property string maskLightboxUrl: ""
    property string maskLightboxTitle: ""

    function openMaskLightbox(url, title) {
        maskLightboxUrl = url || ""
        maskLightboxTitle = title || "Previsualización de Máscara"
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
        if (!selectedObjectId || selectedObjectId === "") return null
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].id === selectedObjectId) return objects[i]
        }
        return null
    }

    function canAddObjectType(type) {
        if (type === "password_input" || type === "password_submit" || type === "auth_feedback") {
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
        var authFeedbackCount = 0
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
            } else if (obj.type === "auth_feedback") {
                authFeedbackCount++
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
            errors.push("Campo de contraseña (" + passInputCount + ")")
        }
        if (passSubmitCount > 1) {
            errors.push("Botón de enviar (" + passSubmitCount + ")")
        }
        if (authFeedbackCount > 1) {
            errors.push("Mensaje de Autenticación (" + authFeedbackCount + ")")
        }
        if (powerActionCounts["shutdown"] > 1) {
            errors.push("Botón Apagar (" + powerActionCounts["shutdown"] + ")")
        }
        if (powerActionCounts["reboot"] > 1) {
            errors.push("Botón Reiniciar (" + powerActionCounts["reboot"] + ")")
        }
        if (powerActionCounts["suspend"] > 1) {
            errors.push("Botón Suspender (" + powerActionCounts["suspend"] + ")")
        }
        if (powerActionCounts["logout"] > 1) {
            errors.push("Botón Cerrar Sesión (" + powerActionCounts["logout"] + ")")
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

        if (target.type === "auth_feedback") {
            var afCount = 0
            for (var a = 0; a < objects.length; a++) {
                if (objects[a].type === "auth_feedback") afCount++
            }
            return afCount > 1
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
        var count = 0
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].type === type) count++
        }
        var num = count + 1
        var suffix = count > 0 ? (" " + num) : ""
        if (type === "clock") return "Reloj " + num
        if (type === "date") return "Fecha " + num
        if (type === "custom_text") return "Texto " + num
        if (type === "auth_feedback") return "Mensaje de Autenticación" + suffix
        if (type === "shape") return "Forma " + num
        if (type === "group") return "Grupo " + num
        if (type === "battery") return "Batería " + num
        if (type === "media") return "Reproductor " + num
        if (type === "wallpaper_mask") return "Recorte de Fondo" + suffix
        if (type === "password_input") return "Campo Contraseña" + suffix
        if (type === "password_submit") return "Botón Enviar" + suffix
        if (type === "power_shutdown") return "Botón Apagar" + suffix
        if (type === "power_reboot") return "Botón Reiniciar" + suffix
        if (type === "power_suspend") return "Botón Suspender" + suffix
        if (type === "power_logout") return "Botón Cerrar Sesión" + suffix
        if (type === "power_button") return "Botón de Energía " + num
        if (type === "media_art") return "Portada de Música" + suffix
        if (type === "media_title") return "Título de Canción" + suffix
        if (type === "media_artist") return "Artista de Canción" + suffix
        if (type === "media_position") return "Tiempo Actual" + suffix
        if (type === "media_duration") return "Duración Total" + suffix
        if (type === "media_prev") return "Pista Anterior" + suffix
        if (type === "media_play_pause") return "Reproducir / Pausar" + suffix
        if (type === "media_next") return "Pista Siguiente" + suffix
        if (type === "media_shuffle") return "Modo Aleatorio" + suffix
        if (type === "media_loop") return "Modo Repetir" + suffix
        if (type === "weather_temp") return "Temperatura " + num
        if (type === "weather_icon") return "Icono de Clima " + num
        return "Elemento " + num
    }

    function getViewportCenterRatio() {
        var sW = (typeof screenWidth === "number" && !isNaN(screenWidth) && screenWidth > 0) ? screenWidth : (activeScreen ? activeScreen.width : 1920)
        var sH = (typeof screenHeight === "number" && !isNaN(screenHeight) && screenHeight > 0) ? screenHeight : (activeScreen ? activeScreen.height : 1080)
        var zoom = (typeof canvasZoom === "number" && !isNaN(canvasZoom) && canvasZoom > 0.05) ? canvasZoom : 1.0
        var panX = (typeof canvasPanX === "number" && !isNaN(canvasPanX)) ? canvasPanX : 0.0
        var panY = (typeof canvasPanY === "number" && !isNaN(canvasPanY)) ? canvasPanY : 0.0

        var canvasCenterX = (sW / 2.0 - panX) / zoom
        var canvasCenterY = (sH / 2.0 - panY) / zoom

        var rx = Number((canvasCenterX / sW).toFixed(4))
        var ry = Number((canvasCenterY / sH).toFixed(4))

        return {
            x: rx,
            y: ry
        }
    }

    function createObjectByType(type, id, name, zIdx) {
        var t = type || "clock"
        var center = getViewportCenterRatio()
        return {
            id: id || (t + "_" + Date.now()),
            type: t,
            name: name || getDefaultNameForType(t),
            zIndex: zIdx !== undefined ? zIdx : (objects.length + 1),
            visible: true,
            locked: false,
            groupId: null,
            collapsed: false,
            childrenIds: [],
            isMaskGroup: false,
            isMask: t === "wallpaper_mask" ? true : false,
            depthCutoutMode: "normal",
            depthCutoutThreshold: 50,
            maskModelName: "birefnet-general",
            invertMask: false,
            maskChoke: 1.5,
            maskFeather: 0.0,
            maskTargetId: null,
            maskTargetIds: [],
            maskCollapsed: false,
            targetScreen: root.activeScreen ? (root.activeScreen === (Quickshell.screens && Quickshell.screens.length > 0 ? Quickshell.screens[0] : null) ? "primary" : (root.activeScreen.name || "primary")) : "primary",
            focusMode: "always",
            responsiveScale: true,
            posX_ratio: center.x,
            posY_ratio: (t === "password_input" || t === "password_submit") ? 0.60 : (t === "auth_feedback" ? 0.66 : (WidgetRegistry.isPowerButton(t) ? 0.90 : (t === "wallpaper_mask" ? 0.50 : center.y))),
            baseWidth: WidgetRegistry.getDefaultDimensions(t).width,
            baseHeight: WidgetRegistry.getDefaultDimensions(t).height,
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
            shapeType: "rectangle",
            radiusUniform: 16.0,
            radiusIndependent: false,
            radiusTopLeft: 16.0,
            radiusTopRight: 16.0,
            radiusBottomRight: 16.0,
            radiusBottomLeft: 16.0,
            fillAlpha: 1.0,
            polygonSides: 3,
            polygonRadius: 0.0,
            circleStart: 0.0,
            circleSweep: 360.0,
            circleRatio: 0.0,
            starPoints: 5,
            starRatio: 0.382,
            starRadius: 0.0,
            glyphOffsetY: 0.0,
            glyphOffsetX: 0.0,
            parallaxFollow: false,
            parallaxFactor: 1.0,
            fontChoice: 0,
            useSystemFont: false,
            customFontFamily: "",
            fontWeight: (t === "date" || t === "weather_temp" || t === "auth_feedback" || t === "media_artist") ? Font.Medium : ((t === "password_input" || t === "media_position" || t === "media_duration") ? Font.Normal : Font.Bold),
            fontItalic: false,
            baseFontSize: t === "password_input" ? 20 : ((t === "date" || t === "weather_temp") ? 32 : (t === "custom_text" ? 24 : (t === "auth_feedback" ? 16 : (t === "media_title" ? 20 : (t === "media_artist" ? 16 : (t === "media_position" || t === "media_duration" ? 14 : 110)))))),
            timeFormat: 0,
            dateFormat: 0,
            customContent: "Quickshell Lockscreen",
            letterSpacing: t === "password_input" ? 3.0 : (t === "auth_feedback" ? 0.5 : 0.0),
            textAlign: "center",
            wrongPasswordColor: Theme.danger ?? "#ff5555",
            capsLockColor: Theme.warning ?? "#f5a97f",
            actionRequiredColor: Theme.warning ?? "#fab387",
            shakeOnFail: true,
            previewState: "fail",
            wrongPasswordText: "",
            capsLockText: "",
            actionRequiredText: "",
            hideWhenNoCover: false,
            hideWhenNoMedia: false,
            visibleCondition: "",
            coverPlaceholderColor: Theme.surface ?? "#2a2a2a",
            isCustomCoverColor: false,
            mediaAction: (t === "media_prev") ? "prev" : ((t === "media_next") ? "next" : ((t === "media_shuffle") ? "shuffle" : ((t === "media_loop") ? "loop" : (t === "media_play_pause" ? "play_pause" : "play_pause")))),
            textColorChoice: (t === "shape" || t === "media_art") ? "surface" : ((t === "password_submit" || WidgetRegistry.isPowerButton(t) || WidgetRegistry.isMediaButton(t)) ? "accent" : "text"),
            powerAction: (t === "power_shutdown") ? "shutdown" : ((t === "power_reboot") ? "reboot" : ((t === "power_suspend") ? "suspend" : ((t === "power_logout") ? "logout" : "shutdown"))),
            iconName: (t === "power_shutdown") ? "shutdown.svg" : ((t === "power_reboot") ? "reboot.svg" : ((t === "power_suspend") ? "suspend.svg" : ((t === "power_logout") ? "logout.svg" : ((t === "media_prev") ? "skip-back.svg" : ((t === "media_play_pause") ? "play.svg" : ((t === "media_next") ? "skip-forward.svg" : ((t === "media_shuffle") ? "shuffle.svg" : ((t === "media_loop") ? "repeat.svg" : ((t === "media_art") ? "music-note.svg" : "send.svg"))))))))),
            hoverPressEffects: true,
            isCustomColor: false,
            customHex: "#ffffff",
            customHue: 0.0,
            customSat: 0.0,
            customVal: 1.0,
            strokeEnabled: false,
            strokeWidth: t === "shape" ? 1.5 : 2.0,
            strokeColorChoice: t === "shape" ? "accent" : "black",
            isCustomStrokeColor: false,
            customStrokeHex: "#000000",
            customStrokeHue: 0.0,
            customStrokeSat: 0.0,
            customStrokeVal: 0.0,
            gradient: LockGradientUtils.createDefaultGradient("accent", "color4", false, "linear"),
            strokeGradient: LockGradientUtils.createDefaultGradient("accent", "text", false, "linear"),
            shadowEnabled: false,
            shadowOffsetX: 4.0,
            shadowOffsetY: 6.0,
            shadowBlur: 0.5,
            shadowColorChoice: "black",
            isCustomShadowColor: false,
            customShadowHex: "#000000",
            customShadowHue: 0.0,
            customShadowSat: 0.0,
            customShadowVal: 0.0,
            customShadowAlpha: 0.85,
            blurEnabled: false,
            blurAmount: 0.85,
            blurMax: 48.0,
            glassTintOpacity: 0.35,
            liquidGlassEnabled: false,
            liquidBezel: 18.0,
            liquidThickness: 24.0,
            liquidIor: 1.5,
            liquidDispersion: 0.06,
            liquidFrost: 1.5,
            liquidSaturation: 1.25,
            liquidRim: 0.75,
            liquidLightAngle: 315.0,
            liquidTintAmount: 0.12,
            isPasswordShapesGroup: false,
            passwordInputId: "",
            useCustomShapes: false,
            glyphGroupId: "",
            glyphDistribution: "cycle",
            glyphSize: 14,
            glyphSpacing: 10,
            expressions: {},
            alias: "",
            state: {},
            hitbox: {},
            actions: {},
            motion: {},
            fadeInMs: 150,
            fadeOutMs: 150,
            fadeDelayMs: 0
        }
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
        commitAction("Añadir " + getDefaultNameForType(type || "clock"))
        requestEditorFocus()
        return newObj
    }

    function addNewObjectFromTemplate(tpl) {
        if (!tpl) return null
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
                { id: "clock_" + (nowMs + 1), name: "Hora (1° Díg.)",   timeFormat: 7,  ox: -42, oy: -56, color: "text" },
                { id: "clock_" + (nowMs + 2), name: "Hora (2° Díg.)",   timeFormat: 8,  ox:  42, oy: -56, color: "accent" },
                { id: "clock_" + (nowMs + 3), name: "Minuto (1° Díg.)", timeFormat: 9,  ox: -42, oy:  56, color: "accent" },
                { id: "clock_" + (nowMs + 4), name: "Minuto (2° Díg.)", timeFormat: 10, ox:  42, oy:  56, color: "text" }
            ]

            var grpW = 196
            var grpH = 236
            var grpObj = {
                id: grpId,
                type: "group",
                name: tpl.name || "Reloj 2×2",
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
            commitAction("Añadir " + grpObj.name)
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
        commitAction("Añadir " + (newObj.name || "Elemento"))
        requestEditorFocus()
        return newObj
    }

    function createNewGroup(name) {
        var center = getViewportCenterRatio()
        var grp = {
            id: "group_" + Date.now(),
            type: "group",
            name: name || "Nuevo Grupo",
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
        commitAction("Crear Grupo")
        requestEditorFocus()
        return grp
    }

    function getObjectWorldCenter(obj) {
        var sW = (screenWidth > 0) ? screenWidth : 1920
        var sH = (screenHeight > 0) ? screenHeight : 1080
        if (!obj) return { x: Math.round(sW * 0.5), y: Math.round(sH * 0.5), rot: 0.0, scaleX: 1.0, scaleY: 1.0 }
        if (obj.groupId) {
            var p = getObjectById(obj.groupId)
            if (p) {
                var pPos = getObjectWorldCenter(p)
                var offX = (obj.groupOffsetX ?? 0) * pPos.scaleX
                var offY = (obj.groupOffsetY ?? 0) * pPos.scaleY
                var rad = pPos.rot * (Math.PI / 180.0)
                var wx = pPos.x + Math.round(offX * Math.cos(rad) - offY * Math.sin(rad))
                var wy = pPos.y + Math.round(offX * Math.sin(rad) + offY * Math.cos(rad))
                var myRot = pPos.rot + (obj.rotation ?? 0.0)
                var mySx = pPos.scaleX * ((obj.scaleX ?? 1.0) * (obj.uniformScale ?? 1.0))
                var mySy = pPos.scaleY * ((obj.scaleY ?? 1.0) * (obj.uniformScale ?? 1.0))
                return { x: wx, y: wy, rot: myRot, scaleX: mySx, scaleY: mySy }
            }
        }
        var rx = obj.posX_ratio ?? 0.5
        var ry = obj.posY_ratio ?? 0.5
        var rot = obj.rotation ?? 0.0
        var sx = (obj.scaleX ?? 1.0) * (obj.uniformScale ?? 1.0)
        var sy = (obj.scaleY ?? 1.0) * (obj.uniformScale ?? 1.0)
        return { x: Math.round(rx * sW), y: Math.round(ry * sH), rot: rot, scaleX: sx, scaleY: sy }
    }

    function recalculateGroupBounds(groupId) {
        if (!groupId) return
        var sW = (screenWidth > 0) ? screenWidth : 1920
        var sH = (screenHeight > 0) ? screenHeight : 1080
        var grp = null
        var children = []
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].id === groupId) grp = objects[i]
            if (objects[i].groupId === groupId) children.push(objects[i])
        }
        if (!grp || children.length === 0) return

        var minX = Infinity, maxX = -Infinity, minY = Infinity, maxY = -Infinity
        for (var c = 0; c < children.length; c++) {
            var ch = children[c]
            var offX = ch.groupOffsetX ?? 0
            var offY = ch.groupOffsetY ?? 0
            var fallbackW = ch.type === "group" ? (ch.groupWidth || 100) : 200
            var fallbackH = ch.type === "group" ? (ch.groupHeight || 60) : 100
            var w = (ch.activeContentWidth > 0 ? ch.activeContentWidth : (ch.baseWidth ?? fallbackW)) * (ch.scaleX ?? 1.0) * (ch.uniformScale ?? 1.0)
            var h = (ch.activeContentHeight > 0 ? ch.activeContentHeight : (ch.baseHeight ?? fallbackH)) * (ch.scaleY ?? 1.0) * (ch.uniformScale ?? 1.0)
            var chCenter = LockGeometry.anchorToVisualCenter(offX, offY, ch.pivotX ?? 0.5, ch.pivotY ?? 0.5, w, h, ch.rotation ?? 0.0)
            var left = chCenter.x - w / 2
            var right = chCenter.x + w / 2
            var top = chCenter.y - h / 2
            var bottom = chCenter.y + h / 2
            if (left < minX) minX = left
            if (right > maxX) maxX = right
            if (top < minY) minY = top
            if (bottom > maxY) maxY = bottom
        }
        var driftX = Math.round((minX + maxX) / 2)
        var driftY = Math.round((minY + maxY) / 2)
        if (driftX !== 0 || driftY !== 0) {
            var grpRot = (grp.rotation ?? 0.0) * (Math.PI / 180.0)
            var grpScaleX = (grp.scaleX ?? 1.0) * (grp.uniformScale ?? 1.0)
            var grpScaleY = (grp.scaleY ?? 1.0) * (grp.uniformScale ?? 1.0)
            var worldDriftX = (driftX * grpScaleX) * Math.cos(grpRot) - (driftY * grpScaleY) * Math.sin(grpRot)
            var worldDriftY = (driftX * grpScaleX) * Math.sin(grpRot) + (driftY * grpScaleY) * Math.cos(grpRot)
            grp.posX_ratio = Number((((grp.posX_ratio ?? 0.5) * sW + worldDriftX) / sW).toFixed(4))
            grp.posY_ratio = Number((((grp.posY_ratio ?? 0.5) * sH + worldDriftY) / sH).toFixed(4))
            if (selectedObjectId === groupId) {
                posX_ratio = grp.posX_ratio
                posY_ratio = grp.posY_ratio
                posX = Math.round(posX_ratio * sW)
                posY = Math.round(posY_ratio * sH)
            }
            for (var dc = 0; dc < children.length; dc++) {
                children[dc].groupOffsetX = (children[dc].groupOffsetX ?? 0) - driftX
                children[dc].groupOffsetY = (children[dc].groupOffsetY ?? 0) - driftY
                if (selectedObjectId === children[dc].id) {
                    groupOffsetX = children[dc].groupOffsetX
                    groupOffsetY = children[dc].groupOffsetY
                }
            }
            minX -= driftX
            maxX -= driftX
            minY -= driftY
            maxY -= driftY

            if (grp.groupId) {
                grp.groupOffsetX = (grp.groupOffsetX ?? 0) + Math.round(worldDriftX)
                grp.groupOffsetY = (grp.groupOffsetY ?? 0) + Math.round(worldDriftY)
                recalculateGroupBounds(grp.groupId)
            }
        }

        var bw = Math.max(100, Math.round((maxX - minX) + 24))
        var bh = Math.max(60, Math.round((maxY - minY) + 24))
        grp.baseWidth = bw
        grp.baseHeight = bh
        grp.groupWidth = bw
        grp.groupHeight = bh
        if (selectedObjectId === groupId) {
            baseWidth = bw
            baseHeight = bh
        }
    }

    function applyGroupLayout(groupId, mode, gap, align) {
        if (!groupId) return
        var newArr = objects.slice()
        var grpIdx = -1
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === groupId && newArr[i].type === "group") {
                grpIdx = i
                break
            }
        }
        if (grpIdx === -1) return

        var grp = Object.assign({}, newArr[grpIdx])
        if (mode !== undefined && mode !== null) grp.layoutMode = mode
        if (gap !== undefined && gap !== null) grp.layoutGap = gap
        if (align !== undefined && align !== null) grp.layoutAlign = align
        newArr[grpIdx] = grp

        var effMode = grp.layoutMode || "none"
        var effGap = grp.layoutGap !== undefined ? grp.layoutGap : 16
        var effAlign = grp.layoutAlign || "center"

        if (effMode !== "none") {
            var childIndices = []
            for (var c = 0; c < newArr.length; c++) {
                if (newArr[c].groupId === groupId) {
                    childIndices.push(c)
                }
            }

            if (childIndices.length > 0) {
                var totalLength = 0
                var childSizes = []

                for (var ci = 0; ci < childIndices.length; ci++) {
                    var ch = newArr[childIndices[ci]]
                    var cw = (ch.activeContentWidth > 0 ? ch.activeContentWidth : (ch.baseWidth || 320)) * (ch.scaleX || 1.0) * (ch.uniformScale || 1.0)
                    var ch_h = (ch.activeContentHeight > 0 ? ch.activeContentHeight : (ch.baseHeight || 130)) * (ch.scaleY || 1.0) * (ch.uniformScale || 1.0)
                    childSizes.push({ w: cw, h: ch_h })
                    if (effMode === "row") {
                        totalLength += cw + (ci > 0 ? effGap : 0)
                    } else if (effMode === "column") {
                        totalLength += ch_h + (ci > 0 ? effGap : 0)
                    }
                }

                var curOffset = -totalLength / 2
                for (var k = 0; k < childIndices.length; k++) {
                    var idx = childIndices[k]
                    var childItem = Object.assign({}, newArr[idx])
                    var cSize = childSizes[k]

                    if (effMode === "row") {
                        childItem.groupOffsetX = Math.round(curOffset + cSize.w / 2)
                        if (effAlign === "start") childItem.groupOffsetY = Math.round(-cSize.h / 2)
                        else if (effAlign === "end") childItem.groupOffsetY = Math.round(cSize.h / 2)
                        else childItem.groupOffsetY = 0
                        curOffset += cSize.w + effGap
                    } else if (effMode === "column") {
                        childItem.groupOffsetY = Math.round(curOffset + cSize.h / 2)
                        if (effAlign === "start") childItem.groupOffsetX = Math.round(-cSize.w / 2)
                        else if (effAlign === "end") childItem.groupOffsetX = Math.round(cSize.w / 2)
                        else childItem.groupOffsetX = 0
                        curOffset += cSize.h + effGap
                    }
                    newArr[idx] = childItem
                }
            }
        }

        objects = newArr
        recalculateGroupBounds(groupId)
        syncFromSelectedObject()
        commitAction("Disposición de Grupo")
    }

    function groupSelectedObjects() {
        var targets = (selectedObjectIds && selectedObjectIds.length > 0) ? selectedObjectIds.slice() : (selectedObjectId ? [selectedObjectId] : [])
        if (targets.length === 0) return

        var sW = (screenWidth > 0) ? screenWidth : 1920
        var sH = (screenHeight > 0) ? screenHeight : 1080

        var minX = Infinity, maxX = -Infinity, minY = Infinity, maxY = -Infinity
        var targetObjs = []

        for (var i = 0; i < objects.length; i++) {
            var o = objects[i]
            if (targets.indexOf(o.id) !== -1) {
                targetObjs.push(o)
                var center = getObjectWorldCenter(o)
                var cx = center.x
                var cy = center.y
                var fallbackW = o.type === "group" ? (o.groupWidth || 100) : 200
                var fallbackH = o.type === "group" ? (o.groupHeight || 60) : 100
                var w = (o.activeContentWidth > 0 ? o.activeContentWidth : (o.baseWidth ?? fallbackW)) * (o.scaleX ?? 1.0) * (o.uniformScale ?? 1.0)
                var h = (o.activeContentHeight > 0 ? o.activeContentHeight : (o.baseHeight ?? fallbackH)) * (o.scaleY ?? 1.0) * (o.uniformScale ?? 1.0)
                var oCenter = LockGeometry.anchorToVisualCenter(cx, cy, o.pivotX ?? 0.5, o.pivotY ?? 0.5, w, h, center.rot)
                var left = oCenter.x - w / 2
                var right = oCenter.x + w / 2
                var top = oCenter.y - h / 2
                var bottom = oCenter.y + h / 2
                if (left < minX) minX = left
                if (right > maxX) maxX = right
                if (top < minY) minY = top
                if (bottom > maxY) maxY = bottom
            }
        }

        if (targetObjs.length === 0) return

        var groupCenterX = (minX + maxX) / 2
        var groupCenterY = (minY + maxY) / 2
        var groupW = Math.max(100, Math.round((maxX - minX) + 24))
        var groupH = Math.max(60, Math.round((maxY - minY) + 24))

        var commonParentGroupId = targetObjs.length > 0 ? targetObjs[0].groupId : null
        for (var cp = 1; cp < targetObjs.length; cp++) {
            if (targetObjs[cp].groupId !== commonParentGroupId) {
                commonParentGroupId = null
                break
            }
        }

        var parentGrp = commonParentGroupId ? getObjectById(commonParentGroupId) : null
        var pWorld = parentGrp ? getObjectWorldCenter(parentGrp) : null
        var pOffX = 0
        var pOffY = 0
        if (pWorld) {
            var invPRad = -pWorld.rot * (Math.PI / 180.0)
            var pdx = groupCenterX - pWorld.x
            var pdy = groupCenterY - pWorld.y
            pOffX = Math.round((pdx * Math.cos(invPRad) - pdy * Math.sin(invPRad)) / Math.max(0.001, pWorld.scaleX))
            pOffY = Math.round((pdx * Math.sin(invPRad) + pdy * Math.cos(invPRad)) / Math.max(0.001, pWorld.scaleY))
        }

        var grp = {
            id: "group_" + Date.now(),
            type: "group",
            name: "Grupo " + (objects.length + 1),
            zIndex: objects.length + 1,
            visible: true,
            locked: false,
            groupId: commonParentGroupId,
            groupOffsetX: commonParentGroupId ? pOffX : null,
            groupOffsetY: commonParentGroupId ? pOffY : null,
            collapsed: false,
            childrenIds: targetObjs.map(function(to) { return to.id }),
            isMaskGroup: false,
            isMask: false,
            maskTargetId: null,
            maskTargetIds: [],
            maskCollapsed: false,
            maskMode: "cutout",
            depthCutoutMode: "normal",
            depthCutoutThreshold: 50,
            posX_ratio: Number((groupCenterX / sW).toFixed(4)),
            posY_ratio: Number((groupCenterY / sH).toFixed(4)),
            baseWidth: groupW,
            baseHeight: groupH,
            groupWidth: groupW,
            groupHeight: groupH,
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
            targetScreen: targetObjs[0].targetScreen ?? "all",
            responsiveScale: false
        }

        var newArr = objects.slice()
        for (var j = 0; j < newArr.length; j++) {
            if (targets.indexOf(newArr[j].id) !== -1) {
                newArr[j] = Object.assign({}, newArr[j])
                newArr[j].groupId = grp.id
                newArr[j].targetScreen = grp.targetScreen
                newArr[j].responsiveScale = false
                var cCenter = getObjectWorldCenter(newArr[j])
                newArr[j].groupOffsetX = Math.round(cCenter.x - groupCenterX)
                newArr[j].groupOffsetY = Math.round(cCenter.y - groupCenterY)
            }
            if (commonParentGroupId && newArr[j].id === commonParentGroupId) {
                newArr[j] = Object.assign({}, newArr[j])
                var updatedChildren = (newArr[j].childrenIds || []).filter(function(cid) {
                    return targets.indexOf(cid) === -1
                })
                updatedChildren.push(grp.id)
                newArr[j].childrenIds = updatedChildren
            }
        }
        // Insertar el grupo contiguo a sus elementos hijos y reasignar zIndex coherente
        var maxTargetIndex = -1
        for (var idx = 0; idx < newArr.length; idx++) {
            if (targets.indexOf(newArr[idx].id) !== -1) {
                if (idx > maxTargetIndex) maxTargetIndex = idx
            }
        }
        if (maxTargetIndex >= 0) {
            newArr.splice(maxTargetIndex + 1, 0, grp)
        } else {
            newArr.push(grp)
        }

        for (var k = 0; k < newArr.length; k++) {
            newArr[k] = Object.assign({}, newArr[k])
            newArr[k].zIndex = k + 1
        }
        objects = newArr
        if (commonParentGroupId) {
            recalculateGroupBounds(commonParentGroupId)
        }
        selectedObjectId = grp.id
        selectedObjectIds = [grp.id]
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction("Agrupar")
        requestEditorFocus()
    }

    function ungroupObject(groupId) {
        if (!groupId) return
        var grp = getObjectById(groupId)
        if (!grp) return
        var sW = (screenWidth > 0) ? screenWidth : 1920
        var sH = (screenHeight > 0) ? screenHeight : 1080
        var grpX = (grp.posX_ratio ?? 0.5) * sW
        var grpY = (grp.posY_ratio ?? 0.5) * sH
        var grpScaleX = (grp.scaleX ?? 1.0) * (grp.uniformScale ?? 1.0)
        var grpScaleY = (grp.scaleY ?? 1.0) * (grp.uniformScale ?? 1.0)
        var grpRotRad = (grp.rotation ?? 0.0) * (Math.PI / 180.0)

        var parentGrpId = grp.groupId
        var parentGrp = parentGrpId ? getObjectById(parentGrpId) : null

        var newArr = []
        var releasedIds = []
        for (var i = 0; i < objects.length; i++) {
            var o = Object.assign({}, objects[i])
            if (o.groupId === groupId) {
                var unrotX = (o.groupOffsetX ?? 0) * grpScaleX
                var unrotY = (o.groupOffsetY ?? 0) * grpScaleY
                if (parentGrp) {
                    o.groupId = parentGrpId
                    var localX = (grp.groupOffsetX ?? 0) + (unrotX * Math.cos(grpRotRad) - unrotY * Math.sin(grpRotRad))
                    var localY = (grp.groupOffsetY ?? 0) + (unrotX * Math.sin(grpRotRad) + unrotY * Math.cos(grpRotRad))
                    o.groupOffsetX = Math.round(localX)
                    o.groupOffsetY = Math.round(localY)
                } else {
                    var absX = grpX + (unrotX * Math.cos(grpRotRad) - unrotY * Math.sin(grpRotRad))
                    var absY = grpY + (unrotX * Math.sin(grpRotRad) + unrotY * Math.cos(grpRotRad))
                    o.posX_ratio = Number((absX / sW).toFixed(4))
                    o.posY_ratio = Number((absY / sH).toFixed(4))
                    o.groupId = null
                    o.groupOffsetX = null
                    o.groupOffsetY = null
                }
                o.scaleX = Number(((o.scaleX ?? 1.0) * (grp.scaleX ?? 1.0)).toFixed(3))
                o.scaleY = Number(((o.scaleY ?? 1.0) * (grp.scaleY ?? 1.0)).toFixed(3))
                o.uniformScale = Number(((o.uniformScale ?? 1.0) * (grp.uniformScale ?? 1.0)).toFixed(3))
                var finalRot = (o.rotation ?? 0.0) + (grp.rotation ?? 0.0)
                while (finalRot > 180) finalRot -= 360
                while (finalRot < -180) finalRot += 360
                o.rotation = Number(finalRot.toFixed(1))
                var finalPerspX = (o.perspectiveX ?? 0.0) + (grp.perspectiveX ?? 0.0)
                var finalPerspY = (o.perspectiveY ?? 0.0) + (grp.perspectiveY ?? 0.0)
                o.perspectiveX = Number(finalPerspX.toFixed(1))
                o.perspectiveY = Number(finalPerspY.toFixed(1))
                if (grp.perspectiveDistance !== undefined && grp.perspectiveDistance !== 800) {
                    o.perspectiveDistance = grp.perspectiveDistance
                }
                releasedIds.push(o.id)
                newArr.push(o)
            } else if (o.id === parentGrpId) {
                var pChildren = (o.childrenIds || []).filter(function(cid) { return cid !== groupId })
                o.childrenIds = pChildren.concat(releasedIds)
                newArr.push(o)
            } else if (o.id !== groupId) {
                newArr.push(o)
            }
        }
        objects = newArr
        if (parentGrpId) {
            recalculateGroupBounds(parentGrpId)
        }
        if (releasedIds.length > 0) {
            selectedObjectId = releasedIds[0]
            selectedObjectIds = releasedIds
        } else {
            selectedObjectId = ""
            selectedObjectIds = []
        }
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction("Desagrupar")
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
        var targets = (selectedObjectIds && selectedObjectIds.length > 0) ? selectedObjectIds.slice() : (selectedObjectId ? [selectedObjectId] : [])
        if (targets.length === 0) return

        var toCopy = []
        for (var i = 0; i < objects.length; i++) {
            var o = objects[i]
            if (targets.indexOf(o.id) !== -1) {
                toCopy.push(JSON.parse(JSON.stringify(o)))
                if (o.type === "group") {
                    for (var j = 0; j < objects.length; j++) {
                        if (isAncestorGroup(o.id, objects[j].id) && targets.indexOf(objects[j].id) === -1) {
                            toCopy.push(JSON.parse(JSON.stringify(objects[j])))
                        }
                    }
                }
            }
        }
        clipboardObjects = toCopy

        if (toCopy.length > 0) {
            console.log("[Editor] Copied " + toCopy.length + " objects to clipboard. Targets: " + JSON.stringify(targets))
            saveFeedback = true
            saveMsg = toCopy.length === 1 ? ("Copiado: " + (toCopy[0].name || toCopy[0].type)) : (toCopy.length + " elementos copiados")
            feedbackTimer.restart()
        }
    }

    function pasteObjects() {
        if (!clipboardObjects || clipboardObjects.length === 0) return

        var idMap = {}
        var now = Date.now()
        for (var i = 0; i < clipboardObjects.length; i++) {
            var oldItem = clipboardObjects[i]
            var newId = oldItem.type + "_" + now + "_" + i
            idMap[oldItem.id] = newId
        }

        var newObjects = objects.slice()
        var newSelectedIds = []
        var primarySelectedId = ""
        var addedCount = 0

        for (var k = 0; k < clipboardObjects.length; k++) {
            var item = JSON.parse(JSON.stringify(clipboardObjects[k]))
            if (!canAddObjectType(item.type)) continue
            var oldId = item.id
            item.id = idMap[oldId]
            item.name = (item.name || item.type) + " (Copia)"
            item.zIndex = newObjects.length + 1

            if (item.groupId && idMap[item.groupId]) {
                item.groupId = idMap[item.groupId]
            } else if (item.groupId) {
                item.groupOffsetX = (item.groupOffsetX ?? 0) + 30
                item.groupOffsetY = (item.groupOffsetY ?? 0) + 30
                for (var gIdx = 0; gIdx < newObjects.length; gIdx++) {
                    if (newObjects[gIdx].id === item.groupId) {
                        newObjects[gIdx] = Object.assign({}, newObjects[gIdx])
                        var cIds = newObjects[gIdx].childrenIds ? newObjects[gIdx].childrenIds.slice() : []
                        cIds.push(item.id)
                        newObjects[gIdx].childrenIds = cIds
                        break
                    }
                }
            } else {
                item.posX_ratio = Math.min(0.95, (item.posX_ratio ?? 0.5) + 0.03)
                item.posY_ratio = Math.min(0.95, (item.posY_ratio ?? 0.5) + 0.03)
            }

            if (item.type === "group" && item.childrenIds) {
                item.childrenIds = item.childrenIds.map(function(cid) {
                    return idMap[cid] || cid
                })
            }

            if (item.isMask) {
                if (item.maskTargetIds && LockGradientUtils.isArrayLike(item.maskTargetIds)) {
                    item.maskTargetIds = item.maskTargetIds.map(function(tid) {
                        return idMap[tid] ? idMap[tid] : tid
                    })
                    item.maskTargetId = item.maskTargetIds.length > 0 ? item.maskTargetIds[0] : null
                } else if (item.maskTargetId && idMap[item.maskTargetId]) {
                    item.maskTargetId = idMap[item.maskTargetId]
                    item.maskTargetIds = [item.maskTargetId]
                }
            }

            newObjects.push(item)
            addedCount++

            if (!item.groupId || !idMap[item.groupId]) {
                newSelectedIds.push(item.id)
                if (primarySelectedId === "") primarySelectedId = item.id
            }
        }

        if (addedCount === 0) return

        for (var z = 0; z < newObjects.length; z++) {
            newObjects[z] = Object.assign({}, newObjects[z])
            newObjects[z].zIndex = z + 1
        }

        objects = newObjects

        for (var n = 0; n < clipboardObjects.length; n++) {
            var orig = clipboardObjects[n]
            if (orig.groupId && !idMap[orig.groupId]) {
                recalculateGroupBounds(orig.groupId)
            } else if (orig.type === "group" && idMap[orig.id]) {
                recalculateGroupBounds(idMap[orig.id])
            }
        }

        if (primarySelectedId !== "") {
            selectedObjectId = primarySelectedId
            selectedObjectIds = newSelectedIds
            syncFromSelectedObject()
        }
        commitObjectsNow()
        commitAction(addedCount === 1 ? "Pegar Elemento" : "Pegar " + addedCount + " Elementos")
        requestEditorFocus()

        saveFeedback = true
        saveMsg = addedCount === 1 ? "Elemento pegado" : (addedCount + " elementos pegados")
        feedbackTimer.restart()
        console.log("[Editor] Pasted " + addedCount + " objects. Primary: " + primarySelectedId + " Total: " + objects.length)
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
        return _objectsByIdMap[id] ?? null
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
        var res = []
        for (var i = 0; i < objects.length; i++) {
            var o = objects[i]
            if (o.id !== maskObjId && !o.isMask) {
                if (o.type === "group" && isAncestorGroup(o.id, maskObjId)) {
                    continue
                }
                res.push(o)
            }
        }
        return res
    }

    function getAvailableMasks() {
        var masks = []
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].isMask) masks.push(objects[i])
        }
        return masks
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
        commitAction("Crear Máscara de Recorte")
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
        commitAction("Reordenar Capa")
        requestEditorFocus()
    }

    function setObjectMask(objId, enabled) {
        var newArr = objects.slice()
        var idx = -1
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === objId) { idx = i; break }
        }
        if (idx === -1) return

        var obj = Object.assign({}, newArr[idx])
        obj.isMask = enabled
        if (enabled) {
            var currentTargets = obj.maskTargetIds ? obj.maskTargetIds.slice() : (obj.maskTargetId ? [obj.maskTargetId] : [])
            if (currentTargets.length === 0) {
                var candidates = []
                for (var j = 0; j < newArr.length; j++) {
                    if (j !== idx && !newArr[j].isMask) {
                        if (newArr[j].type === "group" && isAncestorGroup(newArr[j].id, objId)) {
                            continue
                        }
                        candidates.push({
                            id: newArr[j].id,
                            index: j,
                            z: (newArr[j].zIndex !== undefined && newArr[j].zIndex !== null) ? newArr[j].zIndex : (j + 1)
                        })
                    }
                }
                var objEffectiveZ = (obj.zIndex !== undefined && obj.zIndex !== null) ? obj.zIndex : (idx + 1)
                var belowCandidates = candidates.filter(function(c) {
                    return c.z < objEffectiveZ || (c.z === objEffectiveZ && c.index < idx)
                })
                var selectedTargetId = null
                if (belowCandidates.length > 0) {
                    belowCandidates.sort(function(a, b) {
                        if (b.z !== a.z) return b.z - a.z
                        return b.index - a.index
                    })
                    selectedTargetId = belowCandidates[0].id
                } else if (candidates.length > 0) {
                    candidates.sort(function(a, b) {
                        if (a.z !== b.z) return a.z - b.z
                        return a.index - b.index
                    })
                    selectedTargetId = candidates[0].id
                }
                if (selectedTargetId) {
                    currentTargets = [selectedTargetId]
                }
            }
            obj.maskTargetIds = currentTargets
            obj.maskTargetId = currentTargets.length > 0 ? currentTargets[0] : null
            obj.maskMode = obj.maskMode || "cutout"

            var maxTargetZ = 0
            for (var t = 0; t < currentTargets.length; t++) {
                var target = getObjectById(currentTargets[t])
                if (target) {
                    var tZ = target.zIndex ?? 1
                    if (tZ > maxTargetZ) maxTargetZ = tZ
                }
            }
            var oZ = obj.zIndex ?? (idx + 1)
            if (maxTargetZ > 0 && oZ <= maxTargetZ) {
                obj.zIndex = maxTargetZ + 1
            }
        } else {
            obj.maskTargetIds = []
            obj.maskTargetId = null
        }
        newArr[idx] = obj
        objects = newArr
        syncFromSelectedObject()
    }

    function makeClippingMask(objId) {
        if (!objId && !selectedObjectId) return
        var primaryId = objId || selectedObjectId
        var selIds = (selectedObjectIds && selectedObjectIds.length > 0) ? selectedObjectIds.slice() : [primaryId]

        var newArr = objects.slice()

        if (selIds.length >= 2) {
            var selObjs = []
            for (var i = 0; i < selIds.length; i++) {
                var o = getObjectById(selIds[i])
                if (o && o.type !== "group") selObjs.push(o)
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

            var maskIdx = -1
            for (var m = 0; m < newArr.length; m++) {
                if (newArr[m].id === maskObj.id) { maskIdx = m; break }
            }
            if (maskIdx === -1) return

            var updatedMask = Object.assign({}, newArr[maskIdx])
            updatedMask.isMask = true
            updatedMask.maskMode = updatedMask.maskMode || "cutout"
            updatedMask.maskTargetIds = targetIds
            updatedMask.maskTargetId = targetIds[0]
            newArr[maskIdx] = updatedMask
        } else {
            var idx = -1
            for (var k = 0; k < newArr.length; k++) {
                if (newArr[k].id === primaryId) { idx = k; break }
            }
            if (idx === -1) return
            var curObj = newArr[idx]
            if (curObj.type === "group") return

            var candidates = []
            for (var c = 0; c < newArr.length; c++) {
                var cand = newArr[c]
                if (cand.id !== primaryId && !cand.isMask && cand.type !== "group") {
                    if (curObj.groupId) {
                        if (cand.groupId === curObj.groupId) {
                            candidates.push({ id: cand.id, index: c, z: cand.zIndex ?? (c + 1), inSameGroup: true })
                        }
                    } else if (!cand.groupId) {
                        candidates.push({ id: cand.id, index: c, z: cand.zIndex ?? (c + 1), inSameGroup: false })
                    }
                }
            }

            var objEffectiveZ = curObj.zIndex ?? (idx + 1)
            var belowCandidates = candidates.filter(function(cand) {
                return cand.z < objEffectiveZ || (cand.z === objEffectiveZ && cand.index < idx)
            })

            var targetId = null
            if (belowCandidates.length > 0) {
                belowCandidates.sort(function(a, b) {
                    if (a.inSameGroup !== b.inSameGroup) return a.inSameGroup ? -1 : 1
                    if (b.z !== a.z) return b.z - a.z
                    return b.index - a.index
                })
                targetId = belowCandidates[0].id
            } else if (candidates.length > 0) {
                candidates.sort(function(a, b) {
                    if (a.inSameGroup !== b.inSameGroup) return a.inSameGroup ? -1 : 1
                    return b.z - a.z
                })
                targetId = candidates[0].id
            }

            var updatedObj = Object.assign({}, curObj)
            updatedObj.isMask = true
            updatedObj.maskMode = updatedObj.maskMode || "cutout"
            updatedObj.maskTargetIds = targetId ? [targetId] : []
            updatedObj.maskTargetId = targetId || null
            newArr[idx] = updatedObj
        }

        objects = newArr
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction("Hacer Máscara de Recorte")
    }

    function releaseClippingMask(objId) {
        var id = objId || selectedObjectId
        if (!id) return
        var newArr = objects.slice()
        var idx = -1
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === id) { idx = i; break }
        }
        if (idx === -1) return

        var obj = Object.assign({}, newArr[idx])
        obj.isMask = false
        obj.maskMode = "cutout"
        obj.maskTargetIds = []
        obj.maskTargetId = null
        newArr[idx] = obj

        objects = newArr
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction("Soltar Máscara de Recorte")
    }

    function setMaskMode(objId, mode) {
        var id = objId || selectedObjectId
        if (!id || (mode !== "clipping" && mode !== "cutout")) return
        var newArr = objects.slice()
        var idx = -1
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === id) { idx = i; break }
        }
        if (idx === -1) return

        var obj = Object.assign({}, newArr[idx])
        obj.maskMode = mode
        newArr[idx] = obj

        objects = newArr
        if (selectedObjectId === id) {
            maskMode = mode
        }
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction(mode === "clipping" ? "Modo Máscara de Recorte" : "Modo Calado de Profundidad")
    }

    function setMaskTarget(objId, targetId) {
        var newArr = objects.slice()
        var idx = -1
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === objId) { idx = i; break }
        }
        if (idx === -1) return

        var obj = Object.assign({}, newArr[idx])
        obj.maskTargetIds = targetId ? [targetId] : []
        obj.maskTargetId = targetId || null
        if (targetId) {
            var target = getObjectById(targetId)
            if (target) {
                var tZ = target.zIndex ?? 1
                var oZ = obj.zIndex ?? (idx + 1)
                if (oZ <= tZ) {
                    obj.zIndex = tZ + 1
                }
            }
        }
        newArr[idx] = obj
        objects = newArr
        syncFromSelectedObject()
    }

    function addMaskTarget(maskId, targetId) {
        var newArr = objects.slice()
        var idx = -1
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === maskId) { idx = i; break }
        }
        if (idx === -1) return

        var obj = Object.assign({}, newArr[idx])
        var targets = obj.maskTargetIds ? obj.maskTargetIds.slice() : (obj.maskTargetId ? [obj.maskTargetId] : [])
        if (targets.indexOf(targetId) === -1) {
            targets.push(targetId)
            obj.maskTargetIds = targets
            obj.maskTargetId = targets[0]
            var target = getObjectById(targetId)
            if (target) {
                var tZ = target.zIndex ?? 1
                var oZ = obj.zIndex ?? (idx + 1)
                if (oZ <= tZ) {
                    obj.zIndex = tZ + 1
                }
            }
        }
        newArr[idx] = obj
        objects = newArr
        syncFromSelectedObject()
    }

    function removeMaskTarget(maskId, targetId) {
        var newArr = objects.slice()
        var idx = -1
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === maskId) { idx = i; break }
        }
        if (idx === -1) return

        var obj = Object.assign({}, newArr[idx])
        var targets = obj.maskTargetIds ? obj.maskTargetIds.filter(function(tid) { return tid !== targetId }) : []
        obj.maskTargetIds = targets
        obj.maskTargetId = targets.length > 0 ? targets[0] : null
        newArr[idx] = obj
        objects = newArr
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
        var newArr = objects.slice()
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === maskId) {
                newArr[i] = Object.assign({}, newArr[i])
                newArr[i].maskCollapsed = !newArr[i].maskCollapsed
                break
            }
        }
        objects = newArr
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
        var newArr = objects.slice()
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === objId) {
                var o = Object.assign({}, newArr[i])
                o.maskModelName = modelName
                newArr[i] = o
                break
            }
        }
        objects = newArr
        if (selectedObjectId === objId) {
            maskModelName = modelName
        }

        // Asociar este modelo para los wallpapers de todas las pantallas activas
        if (typeof WallpaperMaskService !== "undefined" && typeof Quickshell !== "undefined" && Quickshell.screens) {
            for (var s = 0; s < Quickshell.screens.length; s++) {
                var scr = Quickshell.screens[s]
                if (scr && scr.name) {
                    var wp = getWallpaperForScreen(scr.name)
                    if (wp) WallpaperMaskService.setWallpaperModel(wp, modelName)
                }
            }
        }

        commitObjectsNow()
        pushHistorySnapshotDebounced("Modelo de Máscara")
    }

    function setWallpaperMaskModelForScreen(objId, modelName, screenName) {
        var scName = screenName || (activeScreen ? activeScreen.name : "")
        var wpPath = getWallpaperForScreen(scName)

        var newArr = objects.slice()
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === objId) {
                var o = Object.assign({}, newArr[i])
                o.maskModelName = modelName
                o.screenModels = {}
                o.wallpaperModels = {}
                newArr[i] = o
                break
            }
        }
        objects = newArr

        if (wpPath && typeof WallpaperMaskService !== "undefined") {
            WallpaperMaskService.setWallpaperModel(wpPath, modelName)
            var inv = (selectedObjectId === objId) ? invertMask : false
            var cVal = (selectedObjectId === objId && maskChoke !== undefined) ? maskChoke : 1.5
            WallpaperMaskService.requestGeneration(wpPath, modelName, inv, true, cVal)
        }

        commitObjectsNow()
        pushHistorySnapshotDebounced("Modelo de Máscara (" + (scName || "Pantalla") + ")")
    }

    function setWallpaperMaskInverted(objId, inverted) {
        var newArr = objects.slice()
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === objId) {
                var o = Object.assign({}, newArr[i])
                o.invertMask = inverted
                newArr[i] = o
                break
            }
        }
        objects = newArr
        if (selectedObjectId === objId) {
            invertMask = inverted
        }
        commitObjectsNow()
        pushHistorySnapshotDebounced("Invertir Máscara")
    }

    function setWallpaperMaskChoke(objId, chokeVal) {
        var newArr = objects.slice()
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === objId) {
                var o = Object.assign({}, newArr[i])
                o.maskChoke = chokeVal
                newArr[i] = o
                break
            }
        }
        objects = newArr
        if (selectedObjectId === objId) {
            maskChoke = chokeVal
        }
        commitObjectsNow()
        pushHistorySnapshotDebounced("Ceñido de Máscara")
    }

    function setDepthCutoutMode(objId, mode) {
        var newArr = objects.slice()
        var isGrp = false
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === objId) {
                var o = Object.assign({}, newArr[i])
                o.depthCutoutMode = mode
                newArr[i] = o
                isGrp = (o.type === "group")
                break
            }
        }
        if (isGrp) {
            for (var j = 0; j < newArr.length; j++) {
                if (newArr[j].groupId === objId) {
                    var child = Object.assign({}, newArr[j])
                    child.depthCutoutMode = mode
                    newArr[j] = child
                }
            }
        }
        objects = newArr
        if (selectedObjectId === objId) {
            depthCutoutMode = mode
        }
        commitObjectsNow()
        pushHistorySnapshotDebounced(I18n.t("lockscreen.editor.actions.depth_cutout_mode") || "Modo de Recorte de Profundidad")
    }

    function setDepthCutoutThreshold(objId, threshold) {
        var val = Math.max(1, Math.min(100, Math.round(threshold)))
        var newArr = objects.slice()
        var isGrp = false
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === objId) {
                var o = Object.assign({}, newArr[i])
                o.depthCutoutThreshold = val
                newArr[i] = o
                isGrp = (o.type === "group")
                break
            }
        }
        if (isGrp) {
            for (var j = 0; j < newArr.length; j++) {
                if (newArr[j].groupId === objId) {
                    var child = Object.assign({}, newArr[j])
                    child.depthCutoutThreshold = val
                    newArr[j] = child
                }
            }
        }
        objects = newArr
        if (selectedObjectId === objId) {
            depthCutoutThreshold = val
        }
        commitObjectsNow()
        pushHistorySnapshotDebounced(I18n.t("lockscreen.editor.actions.depth_cutout_threshold") || "Umbral de Recorte de Profundidad")
    }

    readonly property bool isSelectedObjectWallpaperMaskTarget: {
        if (!selectedObjectId || !objects) return false
        var myId = selectedObjectId
        var cur = getObjectById(myId)
        if (!cur || cur.type === "wallpaper_mask") return false

        var ancestorIds = {}
        var curGid = cur.groupId
        var guardGid1 = 0
        while (curGid && guardGid1++ < 64) {
            ancestorIds[curGid] = true
            var g = getObjectById(curGid)
            curGid = g ? g.groupId : null
        }
        for (var i = 0; i < objects.length; i++) {
            var o = objects[i]
            if (o.type === "wallpaper_mask" && o.visible !== false) {
                var targets = o.maskTargetIds || (o.maskTargetId ? [o.maskTargetId] : [])
                if (targets.indexOf(myId) !== -1) return true
                for (var t = 0; t < targets.length; t++) {
                    if (ancestorIds[targets[t]]) return true
                }
            }
        }
        return false
    }

    function getWallpaperMaskForObject(objId) {
        if (!objId || !objects) return null
        var cur = getObjectById(objId)
        if (!cur) return null

        var ancestorIds = {}
        var curGid = cur.groupId
        var guardGid2 = 0
        while (curGid && guardGid2++ < 64) {
            ancestorIds[curGid] = true
            var g = getObjectById(curGid)
            curGid = g ? g.groupId : null
        }
        var actName = root.activeScreen ? root.activeScreen.name : ""
        var targetScreen = cur.targetScreen || actName
        var candidateFallback = null

        for (var i = 0; i < objects.length; i++) {
            var o = objects[i]
            if (o.type === "wallpaper_mask" && o.visible !== false) {
                var targets = o.maskTargetIds || (o.maskTargetId ? [o.maskTargetId] : [])
                var matched = (targets.indexOf(objId) !== -1)
                if (!matched) {
                    for (var t = 0; t < targets.length; t++) {
                        if (ancestorIds[targets[t]]) {
                            matched = true
                            break
                        }
                    }
                }
                if (matched) {
                    if (targetScreen && o.targetScreen === targetScreen) {
                        return o
                    }
                    if (!candidateFallback) {
                        candidateFallback = o
                    }
                }
            }
        }
        return candidateFallback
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
                if (wp && wp !== "" && !generated[wp]) {
                    generated[wp] = true
                    WallpaperMaskService.requestGeneration(wp, mName, inv, true, chokeVal)
                }
            }
        }
        // Fallback: si no se generó nada, usar pantalla activa
        var anyGenerated = false
        for (var k in generated) { anyGenerated = true; break }
        if (!anyGenerated) {
            var fallbackWp = root.getWallpaperForScreen(root.activeScreen)
            if (fallbackWp) {
                WallpaperMaskService.requestGeneration(fallbackWp, mName, inv, true, chokeVal)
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
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].type === "wallpaper_mask") {
                var obj = objects[i]
                if (!actName || obj.targetScreen === actName || (obj.targetScreen === "all" && objects.filter(function(o) { return o.type === "wallpaper_mask" }).length === 1)) {
                    if (!obj.visible) {
                        setObjectVisibility(obj.id, true)
                    }
                    selectedObjectId = obj.id
                    syncFromSelectedObject()
                    return
                }
            }
        }
        var newObj = addNewObject("wallpaper_mask")
        if (newObj && actName) {
            setObjectProperty(newObj.id, "targetScreen", actName)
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
            saveMsg = "Solo se permiten formas o subgrupos dentro de las Formas de Contraseña"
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
        var specialGroup = createObjectByType("group", shapesGroupId, "Formas de Contraseña")
        specialGroup.isPasswordShapesGroup = true
        specialGroup.passwordInputId = pwdObj ? pwdObj.id : ""

        // Posicionar fuera del espacio de pantalla por defecto (abajo del marco visible)
        specialGroup.posX_ratio = pwdObj ? pwdObj.posX_ratio : 0.5
        specialGroup.posY_ratio = 1.15

        var groupAbsX = specialGroup.posX_ratio * sW
        var groupAbsY = specialGroup.posY_ratio * sH

        var shape1Id = "pwd_shape_rect_" + Date.now()
        var shape1 = createObjectByType("shape", shape1Id, "Cuadrado", specialGroup.zIndex + 1)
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
        var shape2 = createObjectByType("shape", shape2Id, "Círculo", specialGroup.zIndex + 2)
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
        var subGroup = createObjectByType("group", subGroupId, "Cruz Compuesta", specialGroup.zIndex + 3)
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
        var subChild1 = createObjectByType("shape", subChild1Id, "Barra Horizontal", subGroup.zIndex + 1)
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
        var subChild2 = createObjectByType("shape", subChild2Id, "Barra Vertical", subGroup.zIndex + 2)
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
        commitAction("Crear Formas de Contraseña")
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
        commitAction("Formas de Contraseña")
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
        commitAction("Extraer Capa")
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

    function setPowerAction(val) {
        powerAction = val
        var icon = "shutdown.svg"
        var newType = "power_shutdown"
        var newDefaultName = "Botón Apagar"
        if (val === "reboot") {
            icon = "reboot.svg"
            newType = "power_reboot"
            newDefaultName = "Botón Reiniciar"
        } else if (val === "suspend") {
            icon = "suspend.svg"
            newType = "power_suspend"
            newDefaultName = "Botón Suspender"
        } else if (val === "logout") {
            icon = "logout.svg"
            newType = "power_logout"
            newDefaultName = "Botón Cerrar Sesión"
        }
        iconName = icon
        if (selectedObject && WidgetRegistry.isPowerButton(selectedObject.type)) {
            selectedObject.type = newType
            var curName = selectedObject.name || ""
            if (curName === "" || curName.indexOf("Botón ") === 0) {
                selectedObject.name = newDefaultName
            }
        }
        syncToSelectedObject()
        commitObjectsNow()
        commitAction("Cambiar Acción a " + val)
    }

    function setHideWhenNoCover(val) {
        hideWhenNoCover = val
        syncToSelectedObject()
        commitObjectsNow()
        commitAction("Cambiar Auto-Ocultar Portada")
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
        commitAction("Cambiar Auto-Ocultar Reproducción")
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
        commitAction("Cambiar Condición de Visibilidad")
    }

    function setMediaAction(val) {
        mediaAction = val
        var icon = "play.svg"
        var newType = "media_play_pause"
        var newDefaultName = "Botón Reproducir / Pausar"
        if (val === "prev") {
            icon = "skip-back.svg"
            newType = "media_prev"
            newDefaultName = "Botón Anterior"
        } else if (val === "next") {
            icon = "skip-forward.svg"
            newType = "media_next"
            newDefaultName = "Botón Siguiente"
        } else if (val === "shuffle") {
            icon = "shuffle.svg"
            newType = "media_shuffle"
            newDefaultName = "Botón Aleatorio"
        } else if (val === "loop") {
            icon = "repeat.svg"
            newType = "media_loop"
            newDefaultName = "Botón Repetir"
        }
        iconName = icon
        if (selectedObject && WidgetRegistry.isMediaButton(selectedObject.type)) {
            selectedObject.type = newType
            var curName = selectedObject.name || ""
            if (curName === "" || curName.indexOf("Botón ") === 0) {
                selectedObject.name = newDefaultName
            }
        }
        syncToSelectedObject()
        commitObjectsNow()
        commitAction("Cambiar Acción Multimedia a " + val)
    }

    function resetActiveObjectTransform() {
        var obj = selectedObject
        if (!obj) return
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
        commitAction("Restablecer Transformación")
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
        var w = (activeContentWidth > 0 ? activeContentWidth : (baseWidth ?? 240)) * (scaleX ?? 1.0) * (uniformScale ?? 1.0)
        var h = (activeContentHeight > 0 ? activeContentHeight : (baseHeight ?? 160)) * (scaleY ?? 1.0) * (uniformScale ?? 1.0)
        var rotRad = (rotation ?? 0.0) * (Math.PI / 180.0)

        var uDx = (pX1 - pX0) * w
        var uDy = (pY1 - pY0) * h
        var deltaWorldX = uDx * Math.cos(rotRad) - uDy * Math.sin(rotRad)
        var deltaWorldY = uDx * Math.sin(rotRad) + uDy * Math.cos(rotRad)

        if (curObj.groupId) {
            var grp = getObjectById(curObj.groupId)
            var pWorld = grp ? getObjectWorldCenter(grp) : null
            if (pWorld) {
                var invPRad = -pWorld.rot * (Math.PI / 180.0)
                var localDx = (deltaWorldX * Math.cos(invPRad) - deltaWorldY * Math.sin(invPRad)) / Math.max(0.001, pWorld.scaleX)
                var localDy = (deltaWorldX * Math.sin(invPRad) + deltaWorldY * Math.cos(invPRad)) / Math.max(0.001, pWorld.scaleY)
                groupOffsetX = Math.round(groupOffsetX + localDx)
                groupOffsetY = Math.round(groupOffsetY + localDy)
            } else {
                groupOffsetX = Math.round(groupOffsetX + deltaWorldX)
                groupOffsetY = Math.round(groupOffsetY + deltaWorldY)
            }
        } else {
            var curScreenX = posX_ratio * sW
            var curScreenY = posY_ratio * sH
            var nextScreenX = curScreenX + deltaWorldX
            var nextScreenY = curScreenY + deltaWorldY
            posX_ratio = Number((nextScreenX / sW).toFixed(4))
            posY_ratio = Number((nextScreenY / sH).toFixed(4))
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
        commitAction("Restablecer Perspectiva")
    }

    function addNewClock() {
        addNewObject("clock")
    }
    function renameObject(id, newName) {
        if (!newName || !newName.trim()) return
        var trimmed = newName.trim()
        var newArr = objects.slice()
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === id) {
                newArr[i].name = trimmed
                break
            }
        }
        objects = newArr
        if (selectedObjectId === id) {
            syncFromSelectedObject()
        }
    }

    function deleteGroupAndChildren(groupId) {
        if (!groupId) return
        var toDelete = {}
        toDelete[groupId] = true
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].groupId === groupId) {
                toDelete[objects[i].id] = true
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
        commitAction("Eliminar Grupo")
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
        commitAction("Eliminar Elemento")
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
        commitAction("Eliminar Elementos")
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
        commitAction("Subir Capa")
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
        commitAction("Bajar Capa")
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
        commitAction("Traer al Frente")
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
        commitAction("Enviar al Fondo")
    }

    function toggleObjectVisibility(id) {
        var targetId = id || selectedObjectId
        if (!targetId) return
        var newArr = objects.map(function(o) {
            if (o.id === targetId) {
                var copy = Object.assign({}, o)
                copy.visible = !copy.visible
                return copy
            }
            return o
        })
        objects = newArr
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction("Alternar Visibilidad")
    }

    function toggleObjectLock(id) {
        var targetId = id || selectedObjectId
        if (!targetId) return
        var newArr = objects.map(function(o) {
            if (o.id === targetId) {
                var copy = Object.assign({}, o)
                copy.locked = !copy.locked
                return copy
            }
            return o
        })
        objects = newArr
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction("Alternar Bloqueo")
    }

    property real activeContentWidth: 320
    property real activeContentHeight: 130

    // ── Propiedades Reactivas del Objeto Activo ─────────────────────────────
    property bool isSyncing: false

    property real posX_ratio: 0.5
    property real posY_ratio: 0.38
    property real posX: 960
    property real posY: 410
    property bool _internalPosUpdating: false

    onScreenWidthChanged: {
        if (!_internalPosUpdating && screenWidth > 0) {
            _internalPosUpdating = true
            posX = Math.round(posX_ratio * screenWidth)
            _internalPosUpdating = false
        }
    }
    onScreenHeightChanged: {
        if (!_internalPosUpdating && screenHeight > 0) {
            _internalPosUpdating = true
            posY = Math.round(posY_ratio * screenHeight)
            _internalPosUpdating = false
        }
    }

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

    onPosXChanged: {
        if (!isSyncing && !_internalPosUpdating && screenWidth > 0) {
            _internalPosUpdating = true
            var r = Number((posX / screenWidth).toFixed(4))
            if (Math.abs(r - posX_ratio) > 0.0001) posX_ratio = r
            _internalPosUpdating = false
        }
        syncToSelectedObject()
    }
    onPosYChanged: {
        if (!isSyncing && !_internalPosUpdating && screenHeight > 0) {
            _internalPosUpdating = true
            var r = Number((posY / screenHeight).toFixed(4))
            if (Math.abs(r - posY_ratio) > 0.0001) posY_ratio = r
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

    // ── Propiedades de Formas Geométricas ──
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

    // ── Propiedades de Parallax y Grupos/Máscaras ──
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
    property bool hoverPressEffects: true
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
        if (!hudVisible || !panelVisible || activeTab !== 2 || !gradientInspectorOpen || !gradientGizmoVisible) return false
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
        pushHistorySnapshotDebounced(isStroke ? "Pegar Degradado de Borde" : "Pegar Degradado")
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

    // ── Propiedades de Formas de Contraseña ──
    property bool useCustomShapes: false
    property string glyphGroupId: ""
    property string glyphDistribution: "cycle"
    property real glyphSize: 14
    property real glyphSpacing: 10

    // ── Propiedades de Feedback de Autenticación ──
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
    function syncFromSelectedObject() {
        var obj = selectedObject
        if (!obj) {
            isSyncing = true
            _lastGradientSyncId = ""
            selectedGradientStopIndex = 0
            activeGradientTarget = "fill"
            groupId = ""
            groupOffsetX = 0
            groupOffsetY = 0
            groupWidth = 200
            groupHeight = 200
            posX_ratio = 0.5
            posY_ratio = 0.38
            posX = Math.round(screenWidth / 2)
            posY = Math.round(screenHeight * 0.38)
            baseWidth = 320
            baseHeight = 130
            activeContentWidth = 320
            activeContentHeight = 130
            pivotX = 0.5
            pivotY = 0.5
            useCustomShapes = false
            glyphGroupId = ""
            glyphDistribution = "cycle"
            glyphSize = 14
            glyphSpacing = 10
            glyphOffsetY = 0.0
            glyphOffsetX = 0.0
            isPasswordShapesGroup = false
            passwordInputId = ""
            expressions = ({})
            alias = ""
            state = ({})
            hitbox = ({})
            actions = ({})
            motion = ({})
            selectedMotionProperty = ""
            fadeInMs = 150
            fadeOutMs = 150
            fadeDelayMs = 0
            isSyncing = false
            return
        }
        isSyncing = true
        groupId = obj.groupId ?? ""
        groupOffsetX = obj.groupOffsetX ?? 0
        groupOffsetY = obj.groupOffsetY ?? 0
        if (obj.groupId) {
            var pGrp = getObjectById(obj.groupId)
            if (pGrp) {
                var pGrpX = (pGrp.posX_ratio ?? 0.5) * screenWidth
                var pGrpY = (pGrp.posY_ratio ?? 0.5) * screenHeight
                var pScaleX = (pGrp.scaleX ?? 1.0) * (pGrp.uniformScale ?? 1.0)
                var pScaleY = (pGrp.scaleY ?? 1.0) * (pGrp.uniformScale ?? 1.0)
                var pGrpRot = (pGrp.rotation ?? 0.0) * (Math.PI / 180.0)
                var unrotX = (obj.groupOffsetX ?? 0) * pScaleX
                var unrotY = (obj.groupOffsetY ?? 0) * pScaleY
                var absX = pGrpX + (unrotX * Math.cos(pGrpRot) - unrotY * Math.sin(pGrpRot))
                var absY = pGrpY + (unrotX * Math.sin(pGrpRot) + unrotY * Math.cos(pGrpRot))
                posX_ratio = screenWidth > 0 ? Number((absX / screenWidth).toFixed(4)) : 0.5
                posY_ratio = screenHeight > 0 ? Number((absY / screenHeight).toFixed(4)) : 0.38
                posX = Math.round(absX)
                posY = Math.round(absY)
            } else {
                posX_ratio = obj.posX_ratio ?? 0.5
                posY_ratio = obj.posY_ratio ?? 0.38
                posX = Math.round(posX_ratio * screenWidth)
                posY = Math.round(posY_ratio * screenHeight)
            }
        } else {
            posX_ratio = obj.posX_ratio ?? 0.5
            posY_ratio = obj.posY_ratio ?? 0.38
            posX = Math.round(posX_ratio * screenWidth)
            posY = Math.round(posY_ratio * screenHeight)
        }
        baseWidth = obj.baseWidth ?? 320
        baseHeight = obj.baseHeight ?? 130
        shapeType = obj.shapeType ?? "rectangle"

        if (obj.type === "shape" || obj.type === "media_art") {
            activeContentWidth = obj.baseWidth ?? (shapeType === "circle" || shapeType === "star" ? 160 : (obj.type === "media_art" ? 160 : 240))
            activeContentHeight = obj.baseHeight ?? 160
        } else if (obj.type === "media_title" || obj.type === "media_artist" || obj.type === "media_position" || obj.type === "media_duration" || obj.type === "date") {
            activeContentWidth = obj.baseWidth ?? (obj.type === "date" ? 260 : (obj.type === "media_position" || obj.type === "media_duration" ? 60 : 218))
            activeContentHeight = obj.baseHeight ?? (obj.type === "date" ? 36 : (obj.type === "media_artist" || obj.type === "media_position" || obj.type === "media_duration" ? 18 : 20))
        } else if (obj.type === "clock" || obj.type === "custom_text") {
            activeContentWidth = obj.baseWidth ?? (obj.type === "custom_text" ? 240 : 280)
            activeContentHeight = obj.baseHeight ?? (obj.type === "custom_text" ? 32 : 60)
        } else if (obj.type === "weather_icon") {
            activeContentWidth = obj.baseWidth ?? 36
            activeContentHeight = obj.baseHeight ?? 36
        } else if (obj.type === "weather_temp") {
            activeContentWidth = obj.baseWidth ?? 80
            activeContentHeight = obj.baseHeight ?? 40
        } else {
            activeContentWidth = 0
            activeContentHeight = 0
        }
        scaleX = obj.scaleX ?? 1.0
        scaleY = obj.scaleY ?? 1.0
        uniformScale = obj.uniformScale ?? 1.0
        rotation = obj.rotation ?? 0.0
        perspectiveX = obj.perspectiveX ?? 0.0
        perspectiveY = obj.perspectiveY ?? 0.0
        perspectiveDistance = obj.perspectiveDistance ?? 800.0
        elementOpacity = obj.elementOpacity ?? 1.0
        pivotX = obj.pivotX ?? 0.5
        pivotY = obj.pivotY ?? 0.5

        radiusUniform = obj.radiusUniform ?? 16.0
        radiusIndependent = obj.radiusIndependent ?? false
        radiusTopLeft = obj.radiusTopLeft ?? (obj.radiusUniform ?? 16.0)
        radiusTopRight = obj.radiusTopRight ?? (obj.radiusUniform ?? 16.0)
        radiusBottomRight = obj.radiusBottomRight ?? (obj.radiusUniform ?? 16.0)
        radiusBottomLeft = obj.radiusBottomLeft ?? (obj.radiusUniform ?? 16.0)
        fillAlpha = obj.fillAlpha ?? 1.0
        polygonSides = obj.polygonSides ?? 3
        polygonRadius = obj.polygonRadius ?? 0.0
        circleStart = obj.circleStart ?? 0.0
        circleSweep = obj.circleSweep ?? 360.0
        circleRatio = obj.circleRatio ?? 0.0
        starPoints = obj.starPoints ?? 5
        starRatio = obj.starRatio ?? 0.382
        starRadius = obj.starRadius ?? 0.0
        glyphOffsetY = obj.glyphOffsetY ?? 0.0
        glyphOffsetX = obj.glyphOffsetX ?? 0.0

        parallaxFollow = obj.parallaxFollow ?? false
        parallaxFactor = obj.parallaxFactor ?? 1.0
        isMaskGroup = obj.isMaskGroup ?? false
        isMask = obj.isMask ?? false
        maskTargetIds = obj.maskTargetIds ? obj.maskTargetIds.slice() : (obj.maskTargetId ? [obj.maskTargetId] : [])
        maskTargetId = obj.maskTargetId ?? (maskTargetIds.length > 0 ? maskTargetIds[0] : "")
        maskCollapsed = obj.maskCollapsed ?? false
        maskMode = obj.maskMode ?? "cutout"
        maskModelName = (obj.maskModelName && obj.maskModelName !== "silueta") ? obj.maskModelName : "birefnet-general"
        invertMask = obj.invertMask ?? false
        maskChoke = (obj.maskChoke !== undefined && obj.maskChoke !== null) ? obj.maskChoke : 1.5
        maskFeather = (obj.maskFeather !== undefined && obj.maskFeather !== null) ? Number(obj.maskFeather) : 0.0
        depthCutoutMode = obj.depthCutoutMode || "normal"
        depthCutoutThreshold = obj.depthCutoutThreshold !== undefined ? obj.depthCutoutThreshold : 50
        groupLayoutMode = obj.layoutMode ?? "none"
        groupLayoutGap = obj.layoutGap !== undefined ? obj.layoutGap : 16
        groupLayoutAlign = obj.layoutAlign ?? "center"
        groupWidth = obj.groupWidth ?? (obj.baseWidth ?? 200)
        groupHeight = obj.groupHeight ?? (obj.baseHeight ?? 200)

        fontChoice = obj.fontChoice ?? 0
        useSystemFont = obj.useSystemFont ?? false
        customFontFamily = obj.customFontFamily ?? ""
        fontWeight = obj.fontWeight ?? Font.Bold
        fontItalic = obj.fontItalic ?? false
        baseFontSize = obj.baseFontSize ?? (obj.type === "password_input" ? 20 : ((obj.type === "date" || obj.type === "weather_temp") ? 32 : (obj.type === "custom_text" ? 24 : 110)))
        timeFormat = obj.timeFormat ?? 0
        letterSpacing = obj.letterSpacing ?? (obj.type === "password_input" ? 3.0 : 0.0)
        textAlign = obj.textAlign ?? "center"
        iconName = obj.iconName ?? "send.svg"
        hoverPressEffects = obj.hoverPressEffects ?? true
        powerAction = obj.powerAction ?? (obj.type === "power_reboot" ? "reboot" : (obj.type === "power_suspend" ? "suspend" : (obj.type === "power_logout" ? "logout" : "shutdown")))
        mediaAction = obj.mediaAction ?? ((obj.type === "media_prev") ? "prev" : ((obj.type === "media_next") ? "next" : ((obj.type === "media_shuffle") ? "shuffle" : ((obj.type === "media_loop") ? "loop" : "play_pause"))))
        hideWhenNoCover = obj.hideWhenNoCover ?? false
        hideWhenNoMedia = obj.hideWhenNoMedia ?? false
        visibleCondition = obj.visibleCondition || (obj.hideWhenNoMedia ? "hasMedia" : "")

        textColorChoice = obj.textColorChoice ?? "text"
        isCustomColor = obj.isCustomColor ?? false
        customHex = obj.customHex ?? "#ffffff"
        customHue = obj.customHue ?? 0.0
        customSat = obj.customSat ?? 0.0
        customVal = obj.customVal ?? 1.0

        strokeEnabled = obj.strokeEnabled ?? false
        strokeWidth = obj.strokeWidth ?? 2.0
        strokeColorChoice = obj.strokeColorChoice ?? "black"
        isCustomStrokeColor = obj.isCustomStrokeColor ?? false
        customStrokeHex = obj.customStrokeHex ?? "#000000"
        customStrokeHue = obj.customStrokeHue ?? 0.0
        customStrokeSat = obj.customStrokeSat ?? 0.0
        customStrokeVal = obj.customStrokeVal ?? 0.0
        gradient = obj.gradient ? LockGradientUtils.clone(obj.gradient, "accent", "color4") : LockGradientUtils.createDefaultGradient("accent", "color4")
        strokeGradient = obj.strokeGradient ? LockGradientUtils.clone(obj.strokeGradient, "accent", "text") : LockGradientUtils.createDefaultGradient("accent", "text")
        var switchedObj = (_lastGradientSyncId !== obj.id)
        _lastGradientSyncId = obj.id
        if (switchedObj) {
            selectedGradientStopIndex = 0
            if (activeGradientTarget === "stroke" && !(strokeEnabled && strokeGradient && strokeGradient.enabled)) {
                activeGradientTarget = "fill"
            }
        } else {
            var targetG = (activeGradientTarget === "stroke") ? strokeGradient : gradient
            var maxIdx = (targetG && LockGradientUtils.isArrayLike(targetG.stops)) ? Math.max(0, targetG.stops.length - 1) : 0
            selectedGradientStopIndex = Math.max(0, Math.min(maxIdx, selectedGradientStopIndex))
        }

        shadowEnabled = obj.shadowEnabled ?? false
        shadowOffsetX = obj.shadowOffsetX ?? 4.0
        shadowOffsetY = obj.shadowOffsetY ?? 6.0
        shadowBlur = obj.shadowBlur ?? 0.5
        shadowColorChoice = obj.shadowColorChoice ?? "black"
        isCustomShadowColor = obj.isCustomShadowColor ?? false
        customShadowHex = obj.customShadowHex ?? "#000000"
        customShadowHue = obj.customShadowHue ?? 0.0
        customShadowSat = obj.customShadowSat ?? 0.0
        customShadowVal = obj.customShadowVal ?? 0.0
        customShadowAlpha = obj.customShadowAlpha ?? 0.85

        blurEnabled = obj.blurEnabled ?? false
        blurAmount = obj.blurAmount ?? 0.85
        blurMax = obj.blurMax ?? 48.0
        glassTintOpacity = obj.glassTintOpacity ?? 0.35

        liquidGlassEnabled = obj.liquidGlassEnabled ?? false
        liquidBezel = obj.liquidBezel ?? 18.0
        liquidThickness = obj.liquidThickness ?? 24.0
        liquidIor = obj.liquidIor ?? 1.5
        liquidDispersion = obj.liquidDispersion ?? 0.06
        liquidFrost = obj.liquidFrost ?? 1.5
        liquidSaturation = obj.liquidSaturation ?? 1.25
        liquidRim = obj.liquidRim ?? 0.75
        liquidLightAngle = obj.liquidLightAngle ?? 315.0
        liquidTintAmount = obj.liquidTintAmount ?? 0.12

        targetScreen = obj.targetScreen ?? "all"
        focusMode = obj.focusMode ?? "always"
        responsiveScale = obj.responsiveScale ?? true
        type = obj.type ?? "clock"
        dateFormat = obj.dateFormat ?? 0
        customContent = obj.customContent ?? "Quickshell Lockscreen"

        useCustomShapes = obj.useCustomShapes ?? false
        glyphGroupId = obj.glyphGroupId ?? ""
        glyphDistribution = obj.glyphDistribution ?? "cycle"
        glyphSize = obj.glyphSize ?? 14
        glyphSpacing = obj.glyphSpacing ?? 10
        isPasswordShapesGroup = obj.isPasswordShapesGroup ?? false
        passwordInputId = obj.passwordInputId ?? ""

        authWrongPasswordColor = obj.wrongPasswordColor ?? (Theme.danger ?? "#ff5555")
        authCapsLockColor = obj.capsLockColor ?? (Theme.warning ?? "#f5a97f")
        authActionRequiredColor = obj.actionRequiredColor ?? (Theme.warning ?? "#fab387")
        authShakeOnFail = obj.shakeOnFail ?? true
        authPreviewState = obj.previewState ?? "fail"
        authWrongPasswordText = obj.wrongPasswordText ?? ""
        authCapsLockText = obj.capsLockText ?? ""
        authActionRequiredText = obj.actionRequiredText ?? ""
        var targetExprs = (obj.expressions && typeof obj.expressions === "object") ? obj.expressions : ({})
        if (JSON.stringify(expressions) !== JSON.stringify(targetExprs)) {
            expressions = Object.assign({}, targetExprs)
        }
        alias = obj.alias ?? ""
        var targetState = (obj.state && typeof obj.state === "object") ? obj.state : ({})
        if (JSON.stringify(state) !== JSON.stringify(targetState)) {
            state = Object.assign({}, targetState)
        }
        var targetHitbox = (obj.hitbox && typeof obj.hitbox === "object") ? obj.hitbox : ({})
        if (JSON.stringify(hitbox) !== JSON.stringify(targetHitbox)) {
            hitbox = Object.assign({}, targetHitbox)
        }
        var targetActions = (obj.actions && typeof obj.actions === "object") ? obj.actions : ({})
        if (JSON.stringify(actions) !== JSON.stringify(targetActions)) {
            actions = Object.assign({}, targetActions)
        }
        var targetMotion = (obj.motion && typeof obj.motion === "object") ? obj.motion : ({})
        if (JSON.stringify(motion) !== JSON.stringify(targetMotion)) {
            motion = Object.assign({}, targetMotion)
        }
        fadeInMs = obj.fadeInMs ?? 150
        fadeOutMs = obj.fadeOutMs ?? 150
        fadeDelayMs = obj.fadeDelayMs ?? 0
        isSyncing = false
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
        interval: 60
        repeat: false
        onTriggered: {
            var newArr = root.objects.map(function(o) { return root.cloneObj(o) })
            root.objects = newArr
            root.pushHistorySnapshotDebounced(I18n.t("lockscreen.editor.actions.modify_property") || "Modificar Propiedad")
        }
    }

    function commitObjectsNow() {
        if (commitObjectsTimer.running) {
            commitObjectsTimer.stop()
        }
        var newArr = root.objects.map(function(o) { return root.cloneObj(o) })
        root.objects = newArr
    }

    function syncToSelectedObject(immediate) {
        if (isSyncing || !selectedObject) return
        var obj = selectedObject
        if (obj.groupId) {
            obj.groupOffsetX = Math.round(groupOffsetX)
            obj.groupOffsetY = Math.round(groupOffsetY)
            var pGrp = getObjectById(obj.groupId)
            if (pGrp && screenWidth > 0 && screenHeight > 0) {
                var pGrpX = (pGrp.posX_ratio ?? 0.5) * screenWidth
                var pGrpY = (pGrp.posY_ratio ?? 0.5) * screenHeight
                var pScaleX = (pGrp.scaleX ?? 1.0) * (pGrp.uniformScale ?? 1.0)
                var pScaleY = (pGrp.scaleY ?? 1.0) * (pGrp.uniformScale ?? 1.0)
                var pGrpRot = (pGrp.rotation ?? 0.0) * (Math.PI / 180.0)
                var unrotX = obj.groupOffsetX * pScaleX
                var unrotY = obj.groupOffsetY * pScaleY
                var absX = pGrpX + (unrotX * Math.cos(pGrpRot) - unrotY * Math.sin(pGrpRot))
                var absY = pGrpY + (unrotX * Math.sin(pGrpRot) + unrotY * Math.cos(pGrpRot))
                obj.posX_ratio = Number((absX / screenWidth).toFixed(4))
                obj.posY_ratio = Number((absY / screenHeight).toFixed(4))
            }
        } else {
            obj.posX_ratio = Number(posX_ratio.toFixed(4))
            obj.posY_ratio = Number(posY_ratio.toFixed(4))
        }
        obj.baseWidth = Math.round(baseWidth)
        obj.baseHeight = Math.round(baseHeight)
        obj.scaleX = Number(scaleX.toFixed(4))
        obj.scaleY = Number(scaleY.toFixed(4))
        obj.uniformScale = Number(uniformScale.toFixed(4))
        obj.rotation = Number(rotation.toFixed(1))
        obj.perspectiveX = Number(perspectiveX.toFixed(1))
        obj.perspectiveY = Number(perspectiveY.toFixed(1))
        obj.perspectiveDistance = Number(perspectiveDistance.toFixed(1))
        obj.elementOpacity = Number(elementOpacity.toFixed(2))
        obj.pivotX = Number(pivotX.toFixed(3))
        obj.pivotY = Number(pivotY.toFixed(3))

        obj.shapeType = shapeType
        obj.radiusUniform = Number(radiusUniform.toFixed(1))
        obj.radiusIndependent = radiusIndependent
        obj.radiusTopLeft = Number(radiusTopLeft.toFixed(1))
        obj.radiusTopRight = Number(radiusTopRight.toFixed(1))
        obj.radiusBottomRight = Number(radiusBottomRight.toFixed(1))
        obj.radiusBottomLeft = Number(radiusBottomLeft.toFixed(1))
        obj.fillAlpha = Number(fillAlpha.toFixed(2))
        obj.polygonSides = polygonSides
        obj.polygonRadius = Number(polygonRadius.toFixed(1))
        obj.circleStart = Number(circleStart.toFixed(1))
        obj.circleSweep = Number(circleSweep.toFixed(1))
        obj.circleRatio = Number(circleRatio.toFixed(3))
        obj.starPoints = starPoints
        obj.starRatio = Number(starRatio.toFixed(3))
        obj.starRadius = Number(starRadius.toFixed(1))
        obj.glyphOffsetY = Number(glyphOffsetY.toFixed(1))
        obj.glyphOffsetX = Number(glyphOffsetX.toFixed(1))

        obj.parallaxFollow = parallaxFollow
        obj.parallaxFactor = Number(parallaxFactor.toFixed(2))
        obj.isMaskGroup = isMaskGroup
        obj.isMask = isMask
        obj.maskTargetIds = maskTargetIds ? maskTargetIds.slice() : []
        obj.maskTargetId = maskTargetId ? maskTargetId : (obj.maskTargetIds.length > 0 ? obj.maskTargetIds[0] : null)
        obj.maskCollapsed = maskCollapsed
        obj.maskMode = maskMode || "cutout"
        obj.maskModelName = maskModelName
        obj.invertMask = invertMask
        obj.maskChoke = maskChoke
        obj.maskFeather = Number((maskFeather !== undefined ? maskFeather : 0.0).toFixed(1))
        obj.depthCutoutMode = depthCutoutMode
        obj.depthCutoutThreshold = depthCutoutThreshold
        obj.type = type

        obj.fontChoice = fontChoice
        obj.useSystemFont = useSystemFont
        obj.customFontFamily = customFontFamily
        obj.fontWeight = fontWeight
        obj.fontItalic = fontItalic
        obj.baseFontSize = Math.round(baseFontSize)
        obj.timeFormat = timeFormat
        obj.dateFormat = dateFormat
        obj.customContent = customContent
        obj.letterSpacing = Number(letterSpacing.toFixed(1))
        obj.textAlign = textAlign
        obj.iconName = iconName
        obj.hoverPressEffects = hoverPressEffects
        obj.powerAction = powerAction
        obj.mediaAction = mediaAction
        obj.hideWhenNoCover = hideWhenNoCover
        obj.hideWhenNoMedia = hideWhenNoMedia
        obj.visibleCondition = visibleCondition

        obj.textColorChoice = textColorChoice
        obj.isCustomColor = isCustomColor
        obj.customHex = customHex
        obj.customHue = Number(customHue.toFixed(3))
        obj.customSat = Number(customSat.toFixed(3))
        obj.customVal = Number(customVal.toFixed(3))

        obj.strokeEnabled = strokeEnabled
        obj.strokeWidth = Number(strokeWidth.toFixed(1))
        obj.strokeColorChoice = strokeColorChoice
        obj.isCustomStrokeColor = isCustomStrokeColor
        obj.customStrokeHex = customStrokeHex
        obj.customStrokeHue = Number(customStrokeHue.toFixed(3))
        obj.customStrokeSat = Number(customStrokeSat.toFixed(3))
        obj.customStrokeVal = Number(customStrokeVal.toFixed(3))
        obj.gradient = LockGradientUtils.clone(gradient, "accent", "color4")
        obj.strokeGradient = LockGradientUtils.clone(strokeGradient, "accent", "text")

        obj.shadowEnabled = shadowEnabled
        obj.shadowOffsetX = Number(shadowOffsetX.toFixed(1))
        obj.shadowOffsetY = Number(shadowOffsetY.toFixed(1))
        obj.shadowBlur = Number(shadowBlur.toFixed(2))
        obj.shadowColorChoice = shadowColorChoice
        obj.isCustomShadowColor = isCustomShadowColor
        obj.customShadowHex = customShadowHex
        obj.customShadowHue = Number(customShadowHue.toFixed(3))
        obj.customShadowSat = Number(customShadowSat.toFixed(3))
        obj.customShadowVal = Number(customShadowVal.toFixed(3))
        obj.customShadowAlpha = Number(customShadowAlpha.toFixed(2))

        obj.blurEnabled = blurEnabled
        obj.blurAmount = Number(blurAmount.toFixed(2))
        obj.blurMax = Number(blurMax.toFixed(1))
        obj.glassTintOpacity = Number(glassTintOpacity.toFixed(2))

        obj.liquidGlassEnabled = liquidGlassEnabled
        obj.liquidBezel = Number(liquidBezel.toFixed(1))
        obj.liquidThickness = Number(liquidThickness.toFixed(1))
        obj.liquidIor = Number(liquidIor.toFixed(2))
        obj.liquidDispersion = Number(liquidDispersion.toFixed(3))
        obj.liquidFrost = Number(liquidFrost.toFixed(1))
        obj.liquidSaturation = Number(liquidSaturation.toFixed(2))
        obj.liquidRim = Number(liquidRim.toFixed(2))
        obj.liquidLightAngle = Number(liquidLightAngle.toFixed(1))
        obj.liquidTintAmount = Number(liquidTintAmount.toFixed(2))

        obj.targetScreen = targetScreen
        if (obj.type === "group") {
            obj.groupWidth = Math.round(groupWidth)
            obj.groupHeight = Math.round(groupHeight)
            for (var c = 0; c < objects.length; c++) {
                if (objects[c].groupId === obj.id) {
                    objects[c].targetScreen = targetScreen
                    objects[c].responsiveScale = responsiveScale
                    objects[c].focusMode = focusMode
                }
            }
        }
        obj.focusMode = focusMode
        obj.responsiveScale = responsiveScale

        obj.useCustomShapes = useCustomShapes
        obj.glyphGroupId = glyphGroupId
        obj.glyphDistribution = glyphDistribution
        obj.glyphSize = Math.round(glyphSize)
        obj.glyphSpacing = Math.round(glyphSpacing)
        obj.isPasswordShapesGroup = isPasswordShapesGroup
        obj.passwordInputId = passwordInputId

        if (obj.type === "auth_feedback") {
            obj.wrongPasswordColor = authWrongPasswordColor
            obj.capsLockColor = authCapsLockColor
            obj.actionRequiredColor = authActionRequiredColor
            obj.shakeOnFail = authShakeOnFail
            obj.previewState = authPreviewState
            obj.wrongPasswordText = authWrongPasswordText
            obj.capsLockText = authCapsLockText
            obj.actionRequiredText = authActionRequiredText
        }

        // ── Multi-select batch property propagation ──────────────────────────
        if (selectedObjectIds && selectedObjectIds.length > 1) {
            var batchProps = [
                "uniformScale", "scaleX", "scaleY", "rotation",
                "pivotX", "pivotY",
                "elementOpacity", "fillAlpha",
                "textColorChoice", "isCustomColor", "customHex",
                "customHue", "customSat", "customVal",
                "strokeEnabled", "strokeWidth", "strokeColorChoice",
                "isCustomStrokeColor", "customStrokeHex",
                "customStrokeHue", "customStrokeSat", "customStrokeVal",
                "shadowEnabled", "shadowOffsetX", "shadowOffsetY", "shadowBlur",
                "shadowColorChoice", "isCustomShadowColor", "customShadowHex",
                "customShadowHue", "customShadowSat", "customShadowVal", "customShadowAlpha",
                "blurEnabled", "blurAmount", "blurMax", "glassTintOpacity",
                "liquidGlassEnabled", "liquidBezel", "liquidThickness", "liquidIor", "liquidDispersion",
                "liquidFrost", "liquidSaturation", "liquidRim", "liquidLightAngle", "liquidTintAmount",
                "gradient", "strokeGradient",
                "timeFormat", "maskFeather",
                "radiusUniform", "hoverPressEffects",
                "fontChoice", "baseFontSize", "letterSpacing", "textAlign",
                "perspectiveX", "perspectiveY", "perspectiveDistance"
            ]
            var otherTargets = []
            for (var si = 0; si < objects.length; si++) {
                var cand = objects[si]
                if (cand.id !== selectedObjectId && cand.type !== "wallpaper_mask" && selectedObjectIds.indexOf(cand.id) !== -1) {
                    otherTargets.push(cand)
                }
            }
            if (otherTargets.length > 0) {
                for (var bi = 0; bi < batchProps.length; bi++) {
                    var bprop = batchProps[bi]
                    if (obj[bprop] !== undefined) {
                        for (var ti = 0; ti < otherTargets.length; ti++) {
                            if (bprop === "gradient" || bprop === "strokeGradient") {
                                otherTargets[ti][bprop] = LockGradientUtils.clone(obj[bprop])
                            } else {
                                otherTargets[ti][bprop] = obj[bprop]
                            }
                        }
                    }
                }
            }
        }

        if (expressions && Object.keys(expressions).length > 0) {
            obj.expressions = Object.assign({}, expressions)
        } else {
            delete obj.expressions
        }

        if (alias && alias.trim() !== "") {
            obj.alias = alias.trim()
        } else {
            delete obj.alias
        }

        if (state && Object.keys(state).length > 0) {
            obj.state = Object.assign({}, state)
        } else {
            delete obj.state
        }

        if (hitbox && Object.keys(hitbox).length > 0) {
            obj.hitbox = Object.assign({}, hitbox)
        } else {
            delete obj.hitbox
        }

        if (actions && Object.keys(actions).length > 0) {
            obj.actions = Object.assign({}, actions)
        } else {
            delete obj.actions
        }

        if (motion && Object.keys(motion).length > 0) {
            obj.motion = Object.assign({}, motion)
        } else {
            delete obj.motion
        }

        if (fadeInMs !== 150) {
            obj.fadeInMs = fadeInMs
        } else {
            delete obj.fadeInMs
        }
        if (fadeOutMs !== 150) {
            obj.fadeOutMs = fadeOutMs
        } else {
            delete obj.fadeOutMs
        }
        if (fadeDelayMs !== 0) {
            obj.fadeDelayMs = fadeDelayMs
        } else {
            delete obj.fadeDelayMs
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
        LockEnv.scanForMediaProgress(root.objects)
        pushHistorySnapshot(I18n.t("lockscreen.editor.actions.modify_property") || "Modificar Expresión")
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
            pushHistorySnapshot(I18n.t("lockscreen.editor.actions.modify_property") || "Modificar Alias")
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
        pushHistorySnapshot(I18n.t("lockscreen.editor.actions.modify_property") || "Modificar Estado")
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
        pushHistorySnapshot(I18n.t("lockscreen.editor.actions.modify_property") || "Modificar Hitbox")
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
        pushHistorySnapshot(I18n.t("lockscreen.editor.actions.modify_property") || "Modificar Acción")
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
        pushHistorySnapshot(I18n.t("lockscreen.editor.actions.modify_property") || "Modificar Movimiento")
    }

    onAliasChanged: syncToSelectedObject()
    onStateChanged: syncToSelectedObject()
    onHitboxChanged: syncToSelectedObject()
    onActionsChanged: syncToSelectedObject()
    onMotionChanged: syncToSelectedObject()
    onFadeInMsChanged: syncToSelectedObject()
    onFadeOutMsChanged: syncToSelectedObject()
    onFadeDelayMsChanged: syncToSelectedObject()
    onGroupWidthChanged: syncToSelectedObject()
    onGroupHeightChanged: syncToSelectedObject()

    onUseCustomShapesChanged: syncToSelectedObject()
    onGlyphGroupIdChanged: syncToSelectedObject()
    onGlyphDistributionChanged: syncToSelectedObject()
    onGlyphSizeChanged: syncToSelectedObject()
    onGlyphSpacingChanged: syncToSelectedObject()

    onAuthWrongPasswordColorChanged: syncToSelectedObject()
    onAuthCapsLockColorChanged: syncToSelectedObject()
    onAuthShakeOnFailChanged: syncToSelectedObject()
    onAuthPreviewStateChanged: syncToSelectedObject()
    onAuthWrongPasswordTextChanged: syncToSelectedObject()
    onAuthCapsLockTextChanged: syncToSelectedObject()

    onScaleXChanged: syncToSelectedObject()
    onScaleYChanged: syncToSelectedObject()
    onUniformScaleChanged: syncToSelectedObject()
    onRotationChanged: syncToSelectedObject()
    onPivotXChanged: syncToSelectedObject()
    onPivotYChanged: syncToSelectedObject()
    onPerspectiveXChanged: syncToSelectedObject()
    onPerspectiveYChanged: syncToSelectedObject()
    onPerspectiveDistanceChanged: syncToSelectedObject()
    onElementOpacityChanged: syncToSelectedObject()
    onTypeChanged: syncToSelectedObject()
    onTargetScreenChanged: syncToSelectedObject()
    onFocusModeChanged: syncToSelectedObject()
    onResponsiveScaleChanged: syncToSelectedObject()
    onFontChoiceChanged: syncToSelectedObject()
    onUseSystemFontChanged: syncToSelectedObject()
    onCustomFontFamilyChanged: syncToSelectedObject()
    onFontWeightChanged: syncToSelectedObject()
    onFontItalicChanged: syncToSelectedObject()
    onBaseFontSizeChanged: syncToSelectedObject()
    onTimeFormatChanged: syncToSelectedObject()
    onDateFormatChanged: syncToSelectedObject()
    onCustomContentChanged: syncToSelectedObject()
    onLetterSpacingChanged: syncToSelectedObject()
    onTextAlignChanged: syncToSelectedObject()
    onIconNameChanged: syncToSelectedObject()
    onTextColorChoiceChanged: syncToSelectedObject()
    onIsCustomColorChanged: syncToSelectedObject()
    onCustomHexChanged: syncToSelectedObject()
    onCustomHueChanged: syncToSelectedObject()
    onCustomSatChanged: syncToSelectedObject()
    onCustomValChanged: syncToSelectedObject()
    onStrokeEnabledChanged: syncToSelectedObject()
    onStrokeWidthChanged: syncToSelectedObject()
    onStrokeColorChoiceChanged: syncToSelectedObject()
    onShadowEnabledChanged: syncToSelectedObject()
    onShadowOffsetXChanged: syncToSelectedObject()
    onShadowOffsetYChanged: syncToSelectedObject()
    onShadowBlurChanged: syncToSelectedObject()
    onShadowColorChoiceChanged: syncToSelectedObject()
    onCustomShadowHexChanged: syncToSelectedObject()
    onCustomShadowHueChanged: syncToSelectedObject()
    onCustomShadowSatChanged: syncToSelectedObject()
    onCustomShadowValChanged: syncToSelectedObject()
    onCustomShadowAlphaChanged: syncToSelectedObject()
    onBlurEnabledChanged: {
        if (blurEnabled && liquidGlassEnabled) {
            liquidGlassEnabled = false
        }
        syncToSelectedObject()
    }
    onBlurAmountChanged: syncToSelectedObject()
    onBlurMaxChanged: syncToSelectedObject()
    onGlassTintOpacityChanged: syncToSelectedObject()
    onLiquidGlassEnabledChanged: {
        if (liquidGlassEnabled && blurEnabled) {
            blurEnabled = false
        }
        syncToSelectedObject()
    }
    onLiquidBezelChanged: syncToSelectedObject()
    onLiquidThicknessChanged: syncToSelectedObject()
    onLiquidIorChanged: syncToSelectedObject()
    onLiquidDispersionChanged: syncToSelectedObject()
    onLiquidFrostChanged: syncToSelectedObject()
    onLiquidSaturationChanged: syncToSelectedObject()
    onLiquidRimChanged: syncToSelectedObject()
    onLiquidLightAngleChanged: syncToSelectedObject()
    onLiquidTintAmountChanged: syncToSelectedObject()
    onShapeTypeChanged: syncToSelectedObject()
    onRadiusUniformChanged: syncToSelectedObject()
    onRadiusIndependentChanged: syncToSelectedObject()
    onRadiusTopLeftChanged: syncToSelectedObject()
    onRadiusTopRightChanged: syncToSelectedObject()
    onRadiusBottomRightChanged: syncToSelectedObject()
    onRadiusBottomLeftChanged: syncToSelectedObject()
    onFillAlphaChanged: syncToSelectedObject()
    onPolygonSidesChanged: syncToSelectedObject()
    onPolygonRadiusChanged: syncToSelectedObject()
    onCircleStartChanged: syncToSelectedObject()
    onCircleSweepChanged: syncToSelectedObject()
    onCircleRatioChanged: syncToSelectedObject()
    onStarPointsChanged: syncToSelectedObject()
    onStarRatioChanged: syncToSelectedObject()
    onStarRadiusChanged: syncToSelectedObject()
    onGlyphOffsetYChanged: syncToSelectedObject()
    onGlyphOffsetXChanged: syncToSelectedObject()
    onParallaxFollowChanged: syncToSelectedObject()
    onParallaxFactorChanged: syncToSelectedObject()
    onIsMaskGroupChanged: syncToSelectedObject()
    onIsMaskChanged: syncToSelectedObject()
    onMaskTargetIdChanged: syncToSelectedObject()
    onMaskTargetIdsChanged: syncToSelectedObject()
    onMaskCollapsedChanged: syncToSelectedObject()
    onMaskModeChanged: syncToSelectedObject()
    onDepthCutoutModeChanged: syncToSelectedObject()
    onDepthCutoutThresholdChanged: syncToSelectedObject()
    onMaskFeatherChanged: syncToSelectedObject()
    onGradientChanged: syncToSelectedObject()
    onStrokeGradientChanged: syncToSelectedObject()

    // ── Resolucción de Familias y Colores Semánticos ─────────────────────────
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

    // ── Configuración de Guías de Cámara y Snapping ──────────────────────────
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

        var selW = sel.type === "group" ? (sel.groupWidth || 200) : Math.max(30, (sel.activeContentWidth > 0 ? sel.activeContentWidth : (sel.baseWidth || 320)) * (sel.scaleX || 1.0) * (sel.uniformScale || 1.0))
        var selH = sel.type === "group" ? (sel.groupHeight || 200) : Math.max(30, (sel.activeContentHeight > 0 ? sel.activeContentHeight : (sel.baseHeight || 130)) * (sel.scaleY || 1.0) * (sel.uniformScale || 1.0))
        var selCx = (sel.posX_ratio ?? 0.5) * sWidth
        var selCy = (sel.posY_ratio ?? 0.5) * sHeight

        var hovW = hov.type === "group" ? (hov.groupWidth || 200) : Math.max(30, (hov.activeContentWidth > 0 ? hov.activeContentWidth : (hov.baseWidth || 320)) * (hov.scaleX || 1.0) * (hov.uniformScale || 1.0))
        var hovH = hov.type === "group" ? (hov.groupHeight || 200) : Math.max(30, (hov.activeContentHeight > 0 ? hov.activeContentHeight : (hov.baseHeight || 130)) * (hov.scaleY || 1.0) * (hov.uniformScale || 1.0))
        var hovCx = (hov.posX_ratio ?? 0.5) * sWidth
        var hovCy = (hov.posY_ratio ?? 0.5) * sHeight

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

    // ── Estado de la Interfaz del Editor (HUD) ──────────────────────────────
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
    property bool isInteracting: false
    property string activeInteractionType: ""
    property bool shiftPressed: false
    property bool ctrlPressed: false
    property bool spacePressed: false

    // ── Zoom y Pan del Canvas ───────────────────────────────────────────────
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

    // ── Feedback y Notificaciones ────────────────────────────────────────────
    property bool saveFeedback: false
    property string saveMsg: "¡Preset guardado!"
    Timer {
        id: feedbackTimer
        interval: 2200
        onTriggered: root.saveFeedback = false
    }

    // ═════════════════════════════════════════════════════════════════════════
    // GESTIÓN DE PRESETS — delegado a PresetManager
    // ═════════════════════════════════════════════════════════════════════════
    PresetManager {
        id: presetManager
        editorState: root
    }

    // ── Thin wrappers (mantiene API pública hacia InspectorPanel) ─────────────
    function refreshPresetsList()              { presetManager.refreshPresetsList() }
    function serializeState(n)                 { return presetManager.serializeState(n) }
    function applyJsonObject(obj)              { presetManager.applyJsonObject(obj) }
    function loadPreset(name)                  { presetManager.loadPreset(name) }
    function applyPresetAsActive(name)         { presetManager.applyPresetAsActive(name) }
    function saveCurrentPreset(name)           { presetManager.saveCurrentPreset(name) }
    function createNewPresetFromDefault(name)  { presetManager.createNewPresetFromDefault(name) }
    function deletePreset(name)                { presetManager.deletePreset(name) }
    // ── Alineaciones Rápidas ─────────────────────────────────────────────────
    function _alignVisualHelper(targetCenterX, targetCenterY) {
        var w = (activeContentWidth > 0 ? activeContentWidth : baseWidth) * scaleX * uniformScale
        var h = (activeContentHeight > 0 ? activeContentHeight : baseHeight) * scaleY * uniformScale
        var anchor = LockGeometry.visualCenterToAnchor(targetCenterX, targetCenterY, pivotX ?? 0.5, pivotY ?? 0.5, w, h, rotation ?? 0.0)
        posX = Math.round(anchor.x)
        posY = Math.round(anchor.y)
    }

    function alignTopLeft() {
        var w = (activeContentWidth > 0 ? activeContentWidth : baseWidth) * scaleX * uniformScale
        var h = (activeContentHeight > 0 ? activeContentHeight : baseHeight) * scaleY * uniformScale
        _alignVisualHelper(w / 2 + screenWidth * 0.06, h / 2 + screenHeight * 0.08)
    }
    function alignTopCenter() {
        var h = (activeContentHeight > 0 ? activeContentHeight : baseHeight) * scaleY * uniformScale
        _alignVisualHelper(screenWidth / 2, h / 2 + screenHeight * 0.08)
    }
    function alignTopRight() {
        var w = (activeContentWidth > 0 ? activeContentWidth : baseWidth) * scaleX * uniformScale
        var h = (activeContentHeight > 0 ? activeContentHeight : baseHeight) * scaleY * uniformScale
        _alignVisualHelper(screenWidth - (w / 2 + screenWidth * 0.06), h / 2 + screenHeight * 0.08)
    }
    function alignCenterLeft() {
        var w = (activeContentWidth > 0 ? activeContentWidth : baseWidth) * scaleX * uniformScale
        _alignVisualHelper(w / 2 + screenWidth * 0.06, screenHeight / 2)
    }
    function alignCenter() {
        _alignVisualHelper(screenWidth / 2, screenHeight / 2)
    }
    function alignCenterRight() {
        var w = (activeContentWidth > 0 ? activeContentWidth : baseWidth) * scaleX * uniformScale
        _alignVisualHelper(screenWidth - (w / 2 + screenWidth * 0.06), screenHeight / 2)
    }
    function alignBottomLeft() {
        var w = (activeContentWidth > 0 ? activeContentWidth : baseWidth) * scaleX * uniformScale
        var h = (activeContentHeight > 0 ? activeContentHeight : baseHeight) * scaleY * uniformScale
        _alignVisualHelper(w / 2 + screenWidth * 0.06, screenHeight - (h / 2 + screenHeight * 0.10))
    }
    function alignBottomCenter() {
        var h = (activeContentHeight > 0 ? activeContentHeight : baseHeight) * scaleY * uniformScale
        _alignVisualHelper(screenWidth / 2, screenHeight - (h / 2 + screenHeight * 0.10))
    }
    function alignBottomRight() {
        var w = (activeContentWidth > 0 ? activeContentWidth : baseWidth) * scaleX * uniformScale
        var h = (activeContentHeight > 0 ? activeContentHeight : baseHeight) * scaleY * uniformScale
        _alignVisualHelper(screenWidth - (w / 2 + screenWidth * 0.06), screenHeight - (h / 2 + screenHeight * 0.10))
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
        commitAction("Restablecer Transformación")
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
            if (targets.indexOf(o.id) !== -1 && o.type !== "wallpaper_mask") {
                targetObjs.push(o)
            }
            if (o.type === "group") {
                groupMap[o.id] = o
            }
        }
        if (targetObjs.length === 0) return

        var itemsInfo = []
        var minLeft = Infinity, maxRight = -Infinity, minTop = Infinity, maxBottom = -Infinity

        for (var j = 0; j < targetObjs.length; j++) {
            var to = targetObjs[j]
            var w = (to.baseWidth ?? 200) * (to.scaleX ?? 1.0) * (to.uniformScale ?? 1.0)
            var h = (to.baseHeight ?? 100) * (to.scaleY ?? 1.0) * (to.uniformScale ?? 1.0)
            var absX = 0, absY = 0, pGrpX = 0, pGrpY = 0

            if (to.groupId && groupMap[to.groupId]) {
                var grp = groupMap[to.groupId]
                pGrpX = (grp.posX_ratio ?? 0.5) * sW
                pGrpY = (grp.posY_ratio ?? 0.5) * sH
                absX = pGrpX + (to.groupOffsetX ?? 0)
                absY = pGrpY + (to.groupOffsetY ?? 0)
            } else {
                absX = (to.posX_ratio ?? 0.5) * sW
                absY = (to.posY_ratio ?? 0.5) * sH
            }

            var pX = to.pivotX ?? 0.5
            var pY = to.pivotY ?? 0.5
            var rot = to.rotation ?? 0.0
            var cPos = LockGeometry.anchorToVisualCenter(absX, absY, pX, pY, w, h, rot)
            var absCx = cPos.x
            var absCy = cPos.y

            var left = absCx - w / 2
            var right = absCx + w / 2
            var top = absCy - h / 2
            var bottom = absCy + h / 2

            if (left < minLeft) minLeft = left
            if (right > maxRight) maxRight = right
            if (top < minTop) minTop = top
            if (bottom > maxBottom) maxBottom = bottom

            itemsInfo.push({
                id: to.id,
                obj: to,
                w: w,
                h: h,
                absX: absX,
                absY: absY,
                absCx: absCx,
                absCy: absCy,
                pGrpX: pGrpX,
                pGrpY: pGrpY,
                pivotX: pX,
                pivotY: pY,
                rotation: rot,
                hasGroup: !!(to.groupId && groupMap[to.groupId])
            })
        }

        var isSingle = (itemsInfo.length === 1)
        var bboxCenterH = isSingle ? (sW / 2) : ((minLeft + maxRight) / 2)
        var bboxCenterV = isSingle ? (sH / 2) : ((minTop + maxBottom) / 2)
        var refLeft = isSingle ? (itemsInfo[0].w / 2 + 24) : minLeft
        var refRight = isSingle ? (sW - itemsInfo[0].w / 2 - 24) : maxRight
        var refTop = isSingle ? (itemsInfo[0].h / 2 + 24) : minTop
        var refBottom = isSingle ? (sH - itemsInfo[0].h / 2 - 24) : maxBottom

        var newPositions = {}

        if (mode === "left") {
            for (var a = 0; a < itemsInfo.length; a++) {
                var itL = itemsInfo[a]
                var targetCxL = isSingle ? refLeft : (refLeft + itL.w / 2)
                var ancL = LockGeometry.visualCenterToAnchor(targetCxL, itL.absCy, itL.pivotX, itL.pivotY, itL.w, itL.h, itL.rotation)
                newPositions[itL.id] = { x: ancL.x, y: ancL.y }
            }
        } else if (mode === "center_h") {
            for (var b = 0; b < itemsInfo.length; b++) {
                var itCh = itemsInfo[b]
                var ancCh = LockGeometry.visualCenterToAnchor(bboxCenterH, itCh.absCy, itCh.pivotX, itCh.pivotY, itCh.w, itCh.h, itCh.rotation)
                newPositions[itCh.id] = { x: ancCh.x, y: ancCh.y }
            }
        } else if (mode === "right") {
            for (var c = 0; c < itemsInfo.length; c++) {
                var itR = itemsInfo[c]
                var targetCxR = isSingle ? refRight : (refRight - itR.w / 2)
                var ancR = LockGeometry.visualCenterToAnchor(targetCxR, itR.absCy, itR.pivotX, itR.pivotY, itR.w, itR.h, itR.rotation)
                newPositions[itR.id] = { x: ancR.x, y: ancR.y }
            }
        } else if (mode === "top") {
            for (var d = 0; d < itemsInfo.length; d++) {
                var itT = itemsInfo[d]
                var targetCyT = isSingle ? refTop : (refTop + itT.h / 2)
                var ancT = LockGeometry.visualCenterToAnchor(itT.absCx, targetCyT, itT.pivotX, itT.pivotY, itT.w, itT.h, itT.rotation)
                newPositions[itT.id] = { x: ancT.x, y: ancT.y }
            }
        } else if (mode === "center_v") {
            for (var e = 0; e < itemsInfo.length; e++) {
                var itCv = itemsInfo[e]
                var ancCv = LockGeometry.visualCenterToAnchor(itCv.absCx, bboxCenterV, itCv.pivotX, itCv.pivotY, itCv.w, itCv.h, itCv.rotation)
                newPositions[itCv.id] = { x: ancCv.x, y: ancCv.y }
            }
        } else if (mode === "bottom") {
            for (var f = 0; f < itemsInfo.length; f++) {
                var itB = itemsInfo[f]
                var targetCyB = isSingle ? refBottom : (refBottom - itB.h / 2)
                var ancB = LockGeometry.visualCenterToAnchor(itB.absCx, targetCyB, itB.pivotX, itB.pivotY, itB.w, itB.h, itB.rotation)
                newPositions[itB.id] = { x: ancB.x, y: ancB.y }
            }
        } else if (mode === "distribute_h") {
            if (itemsInfo.length >= 3) {
                var sortedH = itemsInfo.slice().sort(function(p, q) { return p.absCx - q.absCx })
                var totalItemW = 0
                for (var sh = 0; sh < sortedH.length; sh++) {
                    totalItemW += sortedH[sh].w
                }
                var firstLeft = sortedH[0].absCx - sortedH[0].w / 2
                var lastRight = sortedH[sortedH.length - 1].absCx + sortedH[sortedH.length - 1].w / 2
                var spanH = lastRight - firstLeft
                var gapH = (spanH - totalItemW) / (sortedH.length - 1)

                var curLeft = firstLeft
                for (var dh = 0; dh < sortedH.length; dh++) {
                    var sItemH = sortedH[dh]
                    var targetCx = curLeft + sItemH.w / 2
                    var ancDistH = LockGeometry.visualCenterToAnchor(targetCx, sItemH.absCy, sItemH.pivotX, sItemH.pivotY, sItemH.w, sItemH.h, sItemH.rotation)
                    newPositions[sItemH.id] = { x: ancDistH.x, y: ancDistH.y }
                    curLeft += sItemH.w + gapH
                }
            }
        } else if (mode === "distribute_v") {
            if (itemsInfo.length >= 3) {
                var sortedV = itemsInfo.slice().sort(function(p, q) { return p.absCy - q.absCy })
                var totalItemH = 0
                for (var sv = 0; sv < sortedV.length; sv++) {
                    totalItemH += sortedV[sv].h
                }
                var firstTop = sortedV[0].absCy - sortedV[0].h / 2
                var lastBottom = sortedV[sortedV.length - 1].absCy + sortedV[sortedV.length - 1].h / 2
                var spanV = lastBottom - firstTop
                var gapV = (spanV - totalItemH) / (sortedV.length - 1)

                var curTop = firstTop
                for (var dv = 0; dv < sortedV.length; dv++) {
                    var sItemV = sortedV[dv]
                    var targetCy = curTop + sItemV.h / 2
                    var ancDistV = LockGeometry.visualCenterToAnchor(sItemV.absCx, targetCy, sItemV.pivotX, sItemV.pivotY, sItemV.w, sItemV.h, sItemV.rotation)
                    newPositions[sItemV.id] = { x: ancDistV.x, y: ancDistV.y }
                    curTop += sItemV.h + gapV
                }
            }
        }

        var newArr = objects.slice()
        var affectedGroups = {}
        for (var k = 0; k < newArr.length; k++) {
            var item = newArr[k]
            if (newPositions[item.id]) {
                item = Object.assign({}, item)
                var pos = newPositions[item.id]
                var nRatioX = Number((pos.x / sW).toFixed(4))
                var nRatioY = Number((pos.y / sH).toFixed(4))
                item.posX_ratio = nRatioX
                item.posY_ratio = nRatioY
                if (item.groupId) {
                    affectedGroups[item.groupId] = true
                    var pGx = (groupMap[item.groupId] ? (groupMap[item.groupId].posX_ratio ?? 0.5) : 0.5) * sW
                    var pGy = (groupMap[item.groupId] ? (groupMap[item.groupId].posY_ratio ?? 0.5) : 0.5) * sH
                    item.groupOffsetX = Math.round(pos.x - pGx)
                    item.groupOffsetY = Math.round(pos.y - pGy)
                }
                newArr[k] = item
            }
        }
        objects = newArr
        for (var gid in affectedGroups) {
            recalculateGroupBounds(gid)
        }
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction("Alinear Objetos")
    }

    function nudgeSelectedObjects(deltaPxX, deltaPxY, sW, sH) {
        if (!selectedObjectId && (!selectedObjectIds || selectedObjectIds.length === 0)) return
        var sWidth = (sW && sW > 0) ? sW : (screenWidth > 0 ? screenWidth : 1920)
        var sHeight = (sH && sH > 0) ? sH : (screenHeight > 0 ? screenHeight : 1080)

        var targetIds = (selectedObjectIds && selectedObjectIds.length > 0) ? selectedObjectIds : [selectedObjectId]
        var newArr = objects.slice()
        var affectedGroups = {}

        for (var k = 0; k < newArr.length; k++) {
            var item = newArr[k]
            if (targetIds.indexOf(item.id) !== -1) {
                if (item.locked || item.type === "wallpaper_mask") continue
                item = Object.assign({}, item)
                if (item.groupId) {
                    affectedGroups[item.groupId] = true
                    item.groupOffsetX = (item.groupOffsetX || 0) + deltaPxX
                    item.groupOffsetY = (item.groupOffsetY || 0) + deltaPxY
                } else {
                    var curX = (item.posX_ratio ?? 0.5) * sWidth
                    var curY = (item.posY_ratio ?? 0.5) * sHeight
                    var nextX = curX + deltaPxX
                    var nextY = curY + deltaPxY
                    item.posX_ratio = Number((nextX / sWidth).toFixed(4))
                    item.posY_ratio = Number((nextY / sHeight).toFixed(4))
                }
                newArr[k] = item
            }
        }
        objects = newArr
        for (var gid in affectedGroups) {
            recalculateGroupBounds(gid)
        }
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction("Desplazar Objetos")
    }

    // ── Manipulación de Pantallas y Foco ───────────────────────────────────────
    function setObjectTargetScreen(id, tScreen) {
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].id === id) {
                objects[i].targetScreen = tScreen
                if (selectedObjectId === id) root.targetScreen = tScreen
                if (objects[i].type === "group") {
                    for (var j = 0; j < objects.length; j++) {
                        if (objects[j].groupId === id) {
                            objects[j].targetScreen = tScreen
                        }
                    }
                }
                break
            }
        }
        commitObjectsNow()
    }

    function setObjectFocusMode(id, fMode) {
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].id === id) {
                objects[i].focusMode = fMode
                if (selectedObjectId === id) root.focusMode = fMode
                if (objects[i].type === "group") {
                    for (var j = 0; j < objects.length; j++) {
                        if (objects[j].groupId === id) {
                            objects[j].focusMode = fMode
                        }
                    }
                }
                break
            }
        }
        commitObjectsNow()
    }

    function setObjectResponsiveScale(id, resp) {
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].id === id) {
                objects[i].responsiveScale = resp
                if (selectedObjectId === id) root.responsiveScale = resp
                if (objects[i].type === "group") {
                    for (var j = 0; j < objects.length; j++) {
                        if (objects[j].groupId === id) {
                            objects[j].responsiveScale = resp
                        }
                    }
                }
                break
            }
        }
        commitObjectsNow()
    }

    function moveObjectToScreen(id, targetMon) {
        setObjectTargetScreen(id, targetMon)
    }

    function duplicateObjectToScreen(id, targetMon) {
        commitObjectsNow()
        var src = null
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].id === id) { src = objects[i]; break }
        }
        if (!src) return
        var clone = JSON.parse(JSON.stringify(src))
        clone.id = src.type + "_" + Date.now()
        var monLabel = targetMon === "all" ? "Todas" : targetMon
        clone.name = src.name + " (" + monLabel + ")"
        clone.targetScreen = targetMon
        clone.zIndex = objects.length + 1
        var newArr = objects.slice()
        newArr.push(clone)
        objects = newArr
        selectedObjectId = clone.id
        syncFromSelectedObject()
        commitObjectsNow()
        commitAction("Duplicar a Pantalla")
    }

    // ── Carga Inicial al Completar el Componente ──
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
    }
}
