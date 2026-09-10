import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0
import ".."

Item {
    id: root

    // ── Referencia de pantalla y contenedor ─────────────────────────────────
    property var activeScreen: null
    property real screenWidth: activeScreen ? activeScreen.width : (Quickshell.screens && Quickshell.screens.length > 0 ? Quickshell.screens[0].width : 1920)
    property real screenHeight: activeScreen ? activeScreen.height : (Quickshell.screens && Quickshell.screens.length > 0 ? Quickshell.screens[0].height : 1080)

    function setActiveScreenDirectly(s) {
        if (s && activeScreen !== s) {
            activeScreen = s
        }
    }

    // ── Propiedades de Selección y Filtros Multi-Pantalla ───────────────────
    property string targetScreen: "all"
    property string focusMode: "always"
    property bool responsiveScale: true
    property string previewFocusFilter: "all" // "all" | "realistic"
    property string layersFilterScreen: "all" // "all" | "<screenName>"

    // ── Rutas del Sistema de Presets ─────────────────────────────────────────
    readonly property string presetsDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/presets/lockscreens"
    readonly property string lockscreenConfPath: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/config/lockscreen.conf"
    property var availablePresets: []
    property string activePresetName: LockscreenConfig.activePreset || ""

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
                        if (root.activePresetName !== act) {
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
    property string selectedObjectId: ""
    property var selectedObjectIds: []

    function isObjectSelected(id) {
        if (!id) return false
        if (selectedObjectId === id) return true
        if (selectedObjectIds && selectedObjectIds.indexOf(id) !== -1) return true
        return false
    }

    function selectObject(id, isMulti) {
        commitObjectsNow()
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
    }

    // Objeto activo seleccionado actualmente
    readonly property var selectedObject: {
        if (!selectedObjectId || selectedObjectId === "") return null
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].id === selectedObjectId) return objects[i]
        }
        return null
    }

    function getDefaultNameForType(type) {
        var count = 0
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].type === type) count++
        }
        var num = count + 1
        if (type === "clock") return "Reloj " + num
        if (type === "date") return "Fecha " + num
        if (type === "custom_text") return "Texto " + num
        if (type === "shape") return "Forma " + num
        if (type === "group") return "Grupo " + num
        if (type === "battery") return "Batería " + num
        if (type === "media") return "Reproductor " + num
        return "Elemento " + num
    }

    function createObjectByType(type, id, name, zIdx) {
        var t = type || "clock"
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
            isMask: false,
            maskTargetId: null,
            targetScreen: root.activeScreen ? (root.activeScreen === (Quickshell.screens && Quickshell.screens.length > 0 ? Quickshell.screens[0] : null) ? "primary" : (root.activeScreen.name || "primary")) : "primary",
            focusMode: "always",
            responsiveScale: true,
            posX_ratio: 0.5,
            posY_ratio: t === "date" ? 0.48 : (t === "custom_text" ? 0.54 : (t === "shape" ? 0.40 : (t === "battery" ? 0.20 : (t === "media" ? 0.70 : 0.38)))),
            baseWidth: WidgetRegistry.getDefaultDimensions(t).width,
            baseHeight: WidgetRegistry.getDefaultDimensions(t).height,
            scaleX: 1.0,
            scaleY: 1.0,
            uniformScale: 1.0,
            rotation: 0.0,
            elementOpacity: 1.0,
            shapeType: "rectangle",
            radiusUniform: 16.0,
            radiusIndependent: false,
            radiusTopLeft: 16.0,
            radiusTopRight: 16.0,
            radiusBottomRight: 16.0,
            radiusBottomLeft: 16.0,
            fillAlpha: 1.0,
            parallaxFollow: false,
            parallaxFactor: 1.0,
            fontChoice: 0,
            useSystemFont: false,
            customFontFamily: "",
            fontWeight: t === "date" ? Font.Medium : Font.Bold,
            fontItalic: false,
            baseFontSize: t === "date" ? 32 : (t === "custom_text" ? 24 : 110),
            timeFormat: 0,
            dateFormat: 0,
            customContent: "Quickshell Lockscreen",
            letterSpacing: 0.0,
            textColorChoice: t === "shape" ? "surface" : "text",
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
            glassTintOpacity: 0.35
        }
    }

    function addNewObject(type) {
        var newObj = createObjectByType(type || "clock")
        if (objects.length > 0) {
            newObj.posX_ratio = Math.min(0.85, Math.max(0.15, 0.50 + (objects.length * 0.04)))
            newObj.posY_ratio = Math.min(0.85, Math.max(0.15, newObj.posY_ratio + (objects.length * 0.05)))
        }
        var newArr = objects.slice()
        newArr.push(newObj)
        objects = newArr
        selectedObjectId = newObj.id
        syncFromSelectedObject()
    }

    function addNewObjectFromTemplate(tpl) {
        if (!tpl) return
        var newObj = createObjectByType(tpl.type || "clock")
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
        if (tpl.shapeType !== undefined) newObj.shapeType = tpl.shapeType
        if (tpl.radiusUniform !== undefined) newObj.radiusUniform = tpl.radiusUniform
        if (tpl.radiusIndependent !== undefined) newObj.radiusIndependent = tpl.radiusIndependent
        if (tpl.radiusTopLeft !== undefined) newObj.radiusTopLeft = tpl.radiusTopLeft
        if (tpl.radiusTopRight !== undefined) newObj.radiusTopRight = tpl.radiusTopRight
        if (tpl.radiusBottomRight !== undefined) newObj.radiusBottomRight = tpl.radiusBottomRight
        if (tpl.radiusBottomLeft !== undefined) newObj.radiusBottomLeft = tpl.radiusBottomLeft
        if (tpl.fillAlpha !== undefined) newObj.fillAlpha = tpl.fillAlpha
        if (tpl.parallaxFollow !== undefined) newObj.parallaxFollow = tpl.parallaxFollow
        if (tpl.parallaxFactor !== undefined) newObj.parallaxFactor = tpl.parallaxFactor
        if (tpl.targetScreen !== undefined) newObj.targetScreen = tpl.targetScreen
        if (tpl.focusMode !== undefined) newObj.focusMode = tpl.focusMode
        if (tpl.responsiveScale !== undefined) newObj.responsiveScale = tpl.responsiveScale

        if (objects.length > 0) {
            newObj.posX_ratio = Math.min(0.85, Math.max(0.15, 0.50 + (objects.length * 0.04)))
            newObj.posY_ratio = Math.min(0.85, Math.max(0.15, newObj.posY_ratio + (objects.length * 0.05)))
        }
        var newArr = objects.slice()
        newArr.push(newObj)
        objects = newArr
        selectedObjectId = newObj.id
        syncFromSelectedObject()
    }

    function createNewGroup(name) {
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
            posX_ratio: 0.5,
            posY_ratio: 0.4,
            baseWidth: 360,
            baseHeight: 200,
            scaleX: 1.0,
            scaleY: 1.0,
            uniformScale: 1.0,
            rotation: 0.0,
            elementOpacity: 1.0,
            parallaxFollow: false,
            parallaxFactor: 1.0
        }
        var newArr = objects.slice()
        newArr.push(grp)
        objects = newArr
        selectedObjectId = grp.id
        syncFromSelectedObject()
    }

    function groupSelectedObjects() {
        var targets = (selectedObjectIds && selectedObjectIds.length > 0) ? selectedObjectIds.slice() : (selectedObjectId ? [selectedObjectId] : [])
        if (targets.length === 0) return

        var grp = {
            id: "group_" + Date.now(),
            type: "group",
            name: "Grupo " + (objects.length + 1),
            zIndex: objects.length + 1,
            visible: true,
            locked: false,
            groupId: null,
            collapsed: false,
            childrenIds: targets.slice(),
            isMaskGroup: false,
            isMask: false,
            maskTargetId: null,
            maskMode: "cutout",
            posX_ratio: 0.5,
            posY_ratio: 0.4,
            baseWidth: 360,
            baseHeight: 200,
            scaleX: 1.0,
            scaleY: 1.0,
            uniformScale: 1.0,
            rotation: 0.0,
            elementOpacity: 1.0,
            parallaxFollow: false,
            parallaxFactor: 1.0
        }

        var newArr = objects.slice()
        for (var i = 0; i < newArr.length; i++) {
            if (targets.indexOf(newArr[i].id) !== -1) {
                newArr[i].groupId = grp.id
            }
        }
        newArr.push(grp)
        objects = newArr
        selectedObjectId = grp.id
        selectedObjectIds = [grp.id]
        syncFromSelectedObject()
    }

    function moveObjectToGroup(childId, targetGroupId) {
        if (!targetGroupId || targetGroupId === "none") {
            removeFromGroup(childId)
            return
        }
        removeFromGroup(childId)
        addToGroup(childId, targetGroupId)
    }

    function getObjectById(id) {
        if (!id) return null
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].id === id) return objects[i]
        }
        return null
    }

    function getAvailableMaskTargets(maskObjId) {
        var res = []
        for (var i = 0; i < objects.length; i++) {
            var o = objects[i]
            if (o.id !== maskObjId && o.type !== "group" && !o.isMask) {
                res.push(o)
            }
        }
        return res
    }

    function setObjectMask(objId, enabled) {
        var newArr = objects.slice()
        var idx = -1
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === objId) { idx = i; break }
        }
        if (idx === -1) return

        var obj = newArr[idx]
        obj.isMask = enabled
        if (enabled) {
            if (!obj.maskTargetId) {
                var candidates = []
                for (var j = 0; j < newArr.length; j++) {
                    if (j !== idx && newArr[j].type !== "group" && !newArr[j].isMask) {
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
                obj.maskTargetId = selectedTargetId
            }
            obj.maskMode = "cutout"
            if (obj.maskTargetId) {
                var target = getObjectById(obj.maskTargetId)
                if (target) {
                    var tZ = target.zIndex ?? 1
                    var oZ = obj.zIndex ?? (idx + 1)
                    if (oZ <= tZ) {
                        obj.zIndex = tZ + 1
                    }
                }
            }
        } else {
            obj.maskTargetId = null
        }
        newArr[idx] = obj
        objects = newArr
        syncFromSelectedObject()
    }

    function setMaskTarget(objId, targetId) {
        var newArr = objects.slice()
        var idx = -1
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === objId) { idx = i; break }
        }
        if (idx === -1) return

        var obj = newArr[idx]
        obj.maskTargetId = targetId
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

    function toggleMaskBelow(objId) {
        var obj = getObjectById(objId)
        if (!obj) return
        setObjectMask(objId, !obj.isMask)
    }

    function getAvailableGroups() {
        var grps = []
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].type === "group") grps.push(objects[i])
        }
        return grps
    }

    function addToGroup(childId, groupId) {
        var newArr = objects.slice()
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === childId) {
                newArr[i].groupId = groupId
            }
            if (newArr[i].id === groupId) {
                if (!newArr[i].childrenIds) newArr[i].childrenIds = []
                if (newArr[i].childrenIds.indexOf(childId) === -1) {
                    newArr[i].childrenIds.push(childId)
                }
            }
        }
        objects = newArr
    }

    function removeFromGroup(childId) {
        var newArr = objects.slice()
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === childId) {
                var oldGrpId = newArr[i].groupId
                newArr[i].groupId = null
                if (oldGrpId) {
                    for (var j = 0; j < newArr.length; j++) {
                        if (newArr[j].id === oldGrpId && newArr[j].childrenIds) {
                            newArr[j].childrenIds = newArr[j].childrenIds.filter(function(id) { return id !== childId })
                        }
                    }
                }
            }
        }
        objects = newArr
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

    function resetActiveObjectTransform() {
        var obj = selectedObject
        if (!obj) return
        scaleX = 1.0
        scaleY = 1.0
        uniformScale = 1.0
        rotation = 0.0
        elementOpacity = 1.0
        syncToSelectedObject()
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

    function removeObject(id) {
        removeFromGroup(id)
        var newArr = []
        for (var i = 0; i < objects.length; i++) {
            var obj = objects[i]
            if (obj.id !== id) {
                if (obj.maskTargetId === id) {
                    obj.maskTargetId = null
                    obj.isMask = false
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
    }

    function removeSelectedObjects() {
        var toRemove = (selectedObjectIds && selectedObjectIds.length > 0)
            ? selectedObjectIds.slice()
            : (selectedObjectId ? [selectedObjectId] : [])
        if (toRemove.length === 0) return

        for (var t = 0; t < toRemove.length; t++) {
            removeFromGroup(toRemove[t])
        }

        var newArr = []
        for (var i = 0; i < objects.length; i++) {
            var obj = objects[i]
            if (toRemove.indexOf(obj.id) === -1) {
                if (obj.maskTargetId && toRemove.indexOf(obj.maskTargetId) !== -1) {
                    obj.maskTargetId = null
                    obj.isMask = false
                }
                newArr.push(obj)
            }
        }
        objects = newArr
        selectedObjectIds = []
        selectedObjectId = objects.length > 0 ? objects[0].id : ""
        syncFromSelectedObject()
    }

    function duplicateObject(id) {
        var src = null
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].id === id) { src = objects[i]; break }
        }
        if (!src) return
        var clone = JSON.parse(JSON.stringify(src))
        clone.id = src.type + "_" + Date.now()
        clone.name = src.name + " (Copia)"
        clone.zIndex = objects.length + 1
        clone.posX_ratio = Math.min(0.9, src.posX_ratio + 0.03)
        clone.posY_ratio = Math.min(0.9, src.posY_ratio + 0.04)
        var newArr = objects.slice()
        newArr.push(clone)
        objects = newArr
        selectedObjectId = clone.id
        syncFromSelectedObject()
    }

    function moveLayerUp(id) {
        var idx = -1
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].id === id) { idx = i; break }
        }
        if (idx < 0 || idx >= objects.length - 1) return
        var newArr = objects.slice()
        var temp = newArr[idx]
        newArr[idx] = newArr[idx + 1]
        newArr[idx + 1] = temp
        for (var j = 0; j < newArr.length; j++) {
            newArr[j].zIndex = j + 1
        }
        objects = newArr
        syncFromSelectedObject()
    }

    function moveLayerDown(id) {
        var idx = -1
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].id === id) { idx = i; break }
        }
        if (idx <= 0) return
        var newArr = objects.slice()
        var temp = newArr[idx]
        newArr[idx] = newArr[idx - 1]
        newArr[idx - 1] = temp
        for (var j = 0; j < newArr.length; j++) {
            newArr[j].zIndex = j + 1
        }
        objects = newArr
        syncFromSelectedObject()
    }

    function toggleObjectVisibility(id) {
        var newArr = objects.map(function(o) {
            if (o.id === id) {
                var copy = Object.assign({}, o)
                copy.visible = !copy.visible
                return copy
            }
            return o
        })
        objects = newArr
    }

    function toggleObjectLock(id) {
        var newArr = objects.map(function(o) {
            if (o.id === id) {
                var copy = Object.assign({}, o)
                copy.locked = !copy.locked
                return copy
            }
            return o
        })
        objects = newArr
    }

    property real activeContentWidth: 320
    property real activeContentHeight: 130

    // ── Propiedades Reactivas del Objeto Activo ─────────────────────────────
    property bool isSyncing: false

    property real posX_ratio: 0.5
    property real posY_ratio: 0.38
    property real posX: Math.round(posX_ratio * screenWidth)
    property real posY: Math.round(posY_ratio * screenHeight)

    onPosXChanged: {
        if (!isSyncing && screenWidth > 0) {
            var r = Number((posX / screenWidth).toFixed(4))
            if (Math.abs(r - posX_ratio) > 0.0001) posX_ratio = r
        }
        syncToSelectedObject()
    }
    onPosYChanged: {
        if (!isSyncing && screenHeight > 0) {
            var r = Number((posY / screenHeight).toFixed(4))
            if (Math.abs(r - posY_ratio) > 0.0001) posY_ratio = r
        }
        syncToSelectedObject()
    }
    property real baseWidth: 320
    property real baseHeight: 130
    property real scaleX: 1.0
    property real scaleY: 1.0
    property real uniformScale: 1.0
    property real rotation: 0.0
    property real elementOpacity: 1.0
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

    // ── Propiedades de Parallax y Grupos/Máscaras ──
    property bool parallaxFollow: false
    property real parallaxFactor: 1.0
    property bool isMaskGroup: false
    property bool isMask: false
    property string maskTargetId: ""
    property string maskMode: "cutout"

    property int fontChoice: 0
    property bool useSystemFont: false
    property string customFontFamily: ""
    property int fontWeight: Font.Bold
    property bool fontItalic: false
    property real baseFontSize: 110
    property int timeFormat: 0
    property real letterSpacing: 0.0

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

    function syncFromSelectedObject() {
        var obj = selectedObject
        if (!obj) {
            isSyncing = true
            posX_ratio = 0.5
            posY_ratio = 0.38
            posX = Math.round(screenWidth / 2)
            posY = Math.round(screenHeight * 0.38)
            baseWidth = 320
            baseHeight = 130
            activeContentWidth = 320
            activeContentHeight = 130
            isSyncing = false
            return
        }
        isSyncing = true
        posX_ratio = obj.posX_ratio ?? 0.5
        posY_ratio = obj.posY_ratio ?? 0.38
        posX = Math.round(posX_ratio * screenWidth)
        posY = Math.round(posY_ratio * screenHeight)
        baseWidth = obj.baseWidth ?? 320
        baseHeight = obj.baseHeight ?? 130
        shapeType = obj.shapeType ?? "rectangle"

        if (obj.type === "shape") {
            activeContentWidth = obj.baseWidth ?? (shapeType === "circle" ? 160 : 240)
            activeContentHeight = obj.baseHeight ?? (shapeType === "circle" ? 160 : 160)
        }
        scaleX = obj.scaleX ?? 1.0
        scaleY = obj.scaleY ?? 1.0
        uniformScale = obj.uniformScale ?? 1.0
        rotation = obj.rotation ?? 0.0
        elementOpacity = obj.elementOpacity ?? 1.0

        radiusUniform = obj.radiusUniform ?? 16.0
        radiusIndependent = obj.radiusIndependent ?? false
        radiusTopLeft = obj.radiusTopLeft ?? (obj.radiusUniform ?? 16.0)
        radiusTopRight = obj.radiusTopRight ?? (obj.radiusUniform ?? 16.0)
        radiusBottomRight = obj.radiusBottomRight ?? (obj.radiusUniform ?? 16.0)
        radiusBottomLeft = obj.radiusBottomLeft ?? (obj.radiusUniform ?? 16.0)
        fillAlpha = obj.fillAlpha ?? 1.0

        parallaxFollow = obj.parallaxFollow ?? false
        parallaxFactor = obj.parallaxFactor ?? 1.0
        isMaskGroup = obj.isMaskGroup ?? false
        isMask = obj.isMask ?? false
        maskTargetId = obj.maskTargetId ?? ""
        maskMode = obj.maskMode ?? "cutout"

        fontChoice = obj.fontChoice ?? 0
        useSystemFont = obj.useSystemFont ?? false
        customFontFamily = obj.customFontFamily ?? ""
        fontWeight = obj.fontWeight ?? Font.Bold
        fontItalic = obj.fontItalic ?? false
        baseFontSize = obj.baseFontSize ?? (obj.type === "date" ? 32 : (obj.type === "custom_text" ? 24 : 110))
        timeFormat = obj.timeFormat ?? 0
        letterSpacing = obj.letterSpacing ?? 0.0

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

        targetScreen = obj.targetScreen ?? "all"
        focusMode = obj.focusMode ?? "always"
        responsiveScale = obj.responsiveScale ?? true
        type = obj.type ?? "clock"
        dateFormat = obj.dateFormat ?? 0
        customContent = obj.customContent ?? "Quickshell Lockscreen"
        isSyncing = false
    }

    Timer {
        id: commitObjectsTimer
        interval: 16
        repeat: false
        onTriggered: {
            var newArr = root.objects.map(function(o) { return Object.assign({}, o) })
            root.objects = newArr
        }
    }

    function commitObjectsNow() {
        if (commitObjectsTimer.running) {
            commitObjectsTimer.stop()
        }
        var newArr = root.objects.map(function(o) { return Object.assign({}, o) })
        root.objects = newArr
    }

    function syncToSelectedObject(immediate) {
        if (isSyncing || !selectedObject) return
        var obj = selectedObject
        obj.posX_ratio = Number(posX_ratio.toFixed(4))
        obj.posY_ratio = Number(posY_ratio.toFixed(4))
        obj.baseWidth = Math.round(baseWidth)
        obj.baseHeight = Math.round(baseHeight)
        obj.scaleX = Number(scaleX.toFixed(3))
        obj.scaleY = Number(scaleY.toFixed(3))
        obj.uniformScale = Number(uniformScale.toFixed(3))
        obj.rotation = Number(rotation.toFixed(1))
        obj.elementOpacity = Number(elementOpacity.toFixed(2))

        obj.shapeType = shapeType
        obj.radiusUniform = Number(radiusUniform.toFixed(1))
        obj.radiusIndependent = radiusIndependent
        obj.radiusTopLeft = Number(radiusTopLeft.toFixed(1))
        obj.radiusTopRight = Number(radiusTopRight.toFixed(1))
        obj.radiusBottomRight = Number(radiusBottomRight.toFixed(1))
        obj.radiusBottomLeft = Number(radiusBottomLeft.toFixed(1))
        obj.fillAlpha = Number(fillAlpha.toFixed(2))

        obj.parallaxFollow = parallaxFollow
        obj.parallaxFactor = Number(parallaxFactor.toFixed(2))
        obj.isMaskGroup = isMaskGroup
        obj.isMask = isMask
        obj.maskTargetId = maskTargetId
        obj.maskMode = maskMode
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

        obj.targetScreen = targetScreen
        obj.focusMode = focusMode
        obj.responsiveScale = responsiveScale

        if (immediate === true) {
            commitObjectsNow()
        } else if (!commitObjectsTimer.running) {
            commitObjectsTimer.restart()
        }
    }

    onScaleXChanged: syncToSelectedObject()
    onScaleYChanged: syncToSelectedObject()
    onUniformScaleChanged: syncToSelectedObject()
    onRotationChanged: syncToSelectedObject()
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
    onBlurEnabledChanged: syncToSelectedObject()
    onBlurAmountChanged: syncToSelectedObject()
    onBlurMaxChanged: syncToSelectedObject()
    onGlassTintOpacityChanged: syncToSelectedObject()
    onShapeTypeChanged: syncToSelectedObject()
    onRadiusUniformChanged: syncToSelectedObject()
    onRadiusIndependentChanged: syncToSelectedObject()
    onRadiusTopLeftChanged: syncToSelectedObject()
    onRadiusTopRightChanged: syncToSelectedObject()
    onRadiusBottomRightChanged: syncToSelectedObject()
    onRadiusBottomLeftChanged: syncToSelectedObject()
    onFillAlphaChanged: syncToSelectedObject()
    onParallaxFollowChanged: syncToSelectedObject()
    onParallaxFactorChanged: syncToSelectedObject()
    onIsMaskGroupChanged: syncToSelectedObject()
    onIsMaskChanged: syncToSelectedObject()
    onMaskTargetIdChanged: syncToSelectedObject()
    onMaskModeChanged: syncToSelectedObject()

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
    property bool showThirds: true
    property bool showCenter: true
    property bool showSafeZone: true
    property bool snapEnabled: true
    property real snapThreshold: 10.0

    property bool snappedCenterX: false
    property bool snappedCenterY: false
    property bool snappedThirdLeft: false
    property bool snappedThirdRight: false
    property bool snappedThirdTop: false
    property bool snappedThirdBottom: false

    // ── Estado de la Interfaz del Editor (HUD) ──────────────────────────────
    property bool hudVisible: true
    property bool panelVisible: true
    property bool layersPanelVisible: true
    property bool guidelinesVisible: true
    property bool parallaxPreviewEnabled: true
    property int activeTab: 0
    property bool isInteracting: false
    property string activeInteractionType: ""
    property bool shiftPressed: false
    property bool ctrlPressed: false

    // ── Feedback y Notificaciones ────────────────────────────────────────────
    property bool saveFeedback: false
    property string saveMsg: "¡Preset guardado!"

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
    function alignTopLeft() {
        posX = Math.round(baseWidth * scaleX * uniformScale / 2 + screenWidth * 0.06)
        posY = Math.round(baseHeight * scaleY * uniformScale / 2 + screenHeight * 0.08)
    }
    function alignTopCenter() {
        posX = Math.round(screenWidth / 2)
        posY = Math.round(baseHeight * scaleY * uniformScale / 2 + screenHeight * 0.08)
    }
    function alignTopRight() {
        posX = Math.round(screenWidth - (baseWidth * scaleX * uniformScale / 2 + screenWidth * 0.06))
        posY = Math.round(baseHeight * scaleY * uniformScale / 2 + screenHeight * 0.08)
    }
    function alignCenterLeft() {
        posX = Math.round(baseWidth * scaleX * uniformScale / 2 + screenWidth * 0.06)
        posY = Math.round(screenHeight / 2)
    }
    function alignCenter() {
        posX = Math.round(screenWidth / 2)
        posY = Math.round(screenHeight / 2)
    }
    function alignCenterRight() {
        posX = Math.round(screenWidth - (baseWidth * scaleX * uniformScale / 2 + screenWidth * 0.06))
        posY = Math.round(screenHeight / 2)
    }
    function alignBottomLeft() {
        posX = Math.round(baseWidth * scaleX * uniformScale / 2 + screenWidth * 0.06)
        posY = Math.round(screenHeight - (baseHeight * scaleY * uniformScale / 2 + screenHeight * 0.10))
    }
    function alignBottomCenter() {
        posX = Math.round(screenWidth / 2)
        posY = Math.round(screenHeight - (baseHeight * scaleY * uniformScale / 2 + screenHeight * 0.10))
    }
    function alignBottomRight() {
        posX = Math.round(screenWidth - (baseWidth * scaleX * uniformScale / 2 + screenWidth * 0.06))
        posY = Math.round(screenHeight - (baseHeight * scaleY * uniformScale / 2 + screenHeight * 0.10))
    }

    function resetTransform() {
        posX = Math.round(screenWidth / 2)
        posY = Math.round(screenHeight * 0.38)
        scaleX = 1.0
        scaleY = 1.0
        uniformScale = 1.0
        rotation = 0.0
        elementOpacity = 1.0
    }

    // ── Manipulación de Pantallas y Foco ───────────────────────────────────────
    function setObjectTargetScreen(id, tScreen) {
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].id === id) {
                objects[i].targetScreen = tScreen
                if (selectedObjectId === id) root.targetScreen = tScreen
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
    }

    // ── Carga Inicial al Completar el Componente ──
    Component.onCompleted: {
        var txt = ""
        try { txt = lockscreenConfFile.text() } catch(e) {}
        var confAct = ""
        if (txt && txt.trim() !== "") {
            var m = txt.match(/^activePreset\s*=\s*([^\r\n#]+)/m)
            if (m && m[1]) confAct = m[1].trim().replace(/^['"]|['"]$/g, "")
        }
        var initial = confAct || LockscreenConfig.activePreset || ""
        if (initial !== "") {
            root.activePresetName = initial
            loadPreset(initial)
        } else {
            loadPreset("default")
        }
        refreshPresetsList()
    }
}
