import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0

Item {
    id: root

    // ── Referencia de pantalla y contenedor ─────────────────────────────────
    property real screenWidth: 1920
    property real screenHeight: 1080

    // ── Rutas del Sistema de Presets ─────────────────────────────────────────
    readonly property string presetsDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/presets/lockscreens"
    readonly property string lockscreenConfPath: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/config/lockscreen.conf"
    property var availablePresets: ["custom"]
    property string activePresetName: LockscreenConfig.activePreset || "custom"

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
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].id === selectedObjectId) return objects[i]
        }
        return objects.length > 0 ? objects[0] : null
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
            maskMode: "cutout",
            posX_ratio: 0.5,
            posY_ratio: t === "date" ? 0.48 : (t === "custom_text" ? 0.54 : (t === "shape" ? 0.40 : 0.38)),
            baseWidth: t === "date" ? 340 : (t === "custom_text" ? 280 : (t === "shape" ? 240 : 320)),
            baseHeight: t === "date" ? 60 : (t === "custom_text" ? 50 : (t === "shape" ? 160 : 130)),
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
            parallaxFactor: 0.15,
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
            parallaxFactor: 0.15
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
            parallaxFactor: 0.15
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
                var bestZ = -999999
                var belowId = null
                var objZ = obj.zIndex ?? (idx + 1)
                for (var j = 0; j < newArr.length; j++) {
                    if (j !== idx && newArr[j].type !== "group" && !newArr[j].isMask) {
                        var jZ = newArr[j].zIndex ?? (j + 1)
                        if (jZ < objZ && jZ > bestZ) {
                            bestZ = jZ
                            belowId = newArr[j].id
                        }
                    }
                }
                if (!belowId) {
                    for (var k = 0; k < newArr.length; k++) {
                        if (k !== idx && newArr[k].type !== "group" && !newArr[k].isMask) {
                            belowId = newArr[k].id
                            break
                        }
                    }
                }
                obj.maskTargetId = belowId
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

    function removeObject(id) {
        var newArr = []
        for (var i = 0; i < objects.length; i++) {
            if (objects[i].id !== id) newArr.push(objects[i])
        }
        objects = newArr
        if (selectedObjectId === id) {
            selectedObjectId = objects.length > 0 ? objects[0].id : ""
        }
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
        var newArr = objects.slice()
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === id) {
                newArr[i].visible = !newArr[i].visible
                break
            }
        }
        objects = newArr
    }

    function toggleObjectLock(id) {
        var newArr = objects.slice()
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === id) {
                newArr[i].locked = !newArr[i].locked
                break
            }
        }
        objects = newArr
    }

    property real activeContentWidth: 320
    property real activeContentHeight: 130

    // ── Propiedades Reactivas del Objeto Activo ─────────────────────────────
    property bool isSyncing: false

    property real posX: Math.round(screenWidth / 2)
    property real posY: Math.round(screenHeight * 0.38)
    property real baseWidth: 320
    property real baseHeight: 130
    property real scaleX: 1.0
    property real scaleY: 1.0
    property real uniformScale: 1.0
    property real rotation: 0.0
    property real elementOpacity: 1.0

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
    property real parallaxFactor: 0.15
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
        posX = Math.round((obj.posX_ratio ?? 0.5) * screenWidth)
        posY = Math.round((obj.posY_ratio ?? 0.38) * screenHeight)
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
        parallaxFactor = obj.parallaxFactor ?? 0.15
        isMaskGroup = obj.isMaskGroup ?? false
        isMask = obj.isMask ?? false
        maskTargetId = obj.maskTargetId ?? ""
        maskMode = obj.maskMode ?? "cutout"

        fontChoice = obj.fontChoice ?? 0
        useSystemFont = obj.useSystemFont ?? false
        customFontFamily = obj.customFontFamily ?? ""
        fontWeight = obj.fontWeight ?? Font.Bold
        fontItalic = obj.fontItalic ?? false
        baseFontSize = obj.baseFontSize ?? 110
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
        isSyncing = false
    }

    function syncToSelectedObject() {
        if (isSyncing || !selectedObject) return
        var obj = selectedObject
        obj.posX_ratio = Number((posX / screenWidth).toFixed(4))
        obj.posY_ratio = Number((posY / screenHeight).toFixed(4))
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

        obj.fontChoice = fontChoice
        obj.useSystemFont = useSystemFont
        obj.customFontFamily = customFontFamily
        obj.fontWeight = fontWeight
        obj.fontItalic = fontItalic
        obj.baseFontSize = Math.round(baseFontSize)
        obj.timeFormat = timeFormat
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

        var newArr = objects.slice()
        for (var i = 0; i < newArr.length; i++) {
            if (newArr[i].id === obj.id) { newArr[i] = obj; break }
        }
        objects = newArr
    }

    onPosXChanged: syncToSelectedObject()
    onPosYChanged: syncToSelectedObject()
    onScaleXChanged: syncToSelectedObject()
    onScaleYChanged: syncToSelectedObject()
    onUniformScaleChanged: syncToSelectedObject()
    onRotationChanged: syncToSelectedObject()
    onElementOpacityChanged: syncToSelectedObject()
    onFontChoiceChanged: syncToSelectedObject()
    onUseSystemFontChanged: syncToSelectedObject()
    onCustomFontFamilyChanged: syncToSelectedObject()
    onFontWeightChanged: syncToSelectedObject()
    onFontItalicChanged: syncToSelectedObject()
    onBaseFontSizeChanged: syncToSelectedObject()
    onTimeFormatChanged: syncToSelectedObject()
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
        if (textColorChoice === "accent") return Theme.accent
        if (textColorChoice === "color1") return Theme.color1
        if (textColorChoice === "color2") return Theme.color2
        if (textColorChoice === "color7") return Theme.color7
        if (textColorChoice === "white") return "#ffffff"
        return Theme.text
    }

    function setCustomFromHex(hexStr) {
        var clean = hexStr.trim()
        if (clean.charAt(0) !== "#") clean = "#" + clean
        if (/^#[0-9A-Fa-f]{6}$/.test(clean)) {
            customHex = clean
            var r = parseInt(clean.substring(1, 3), 16) / 255.0
            var g = parseInt(clean.substring(3, 5), 16) / 255.0
            var b = parseInt(clean.substring(5, 7), 16) / 255.0
            var max = Math.max(r, g, b), min = Math.min(r, g, b), d = max - min
            var h = 0, s = max === 0 ? 0 : d / max, v = max
            if (max !== min) {
                if (max === r) h = (g - b) / d + (g < b ? 6 : 0)
                else if (max === g) h = (b - r) / d + 2
                else h = (r - g) / d + 4
                h /= 6
            }
            customHue = h; customSat = s; customVal = v
        }
    }

    function updateHexFromHsv() {
        var c = Qt.hsva(customHue, customSat, customVal, 1.0)
        var r = Math.round(c.r * 255).toString(16).padStart(2, "0")
        var g = Math.round(c.g * 255).toString(16).padStart(2, "0")
        var b = Math.round(c.b * 255).toString(16).padStart(2, "0")
        customHex = "#" + r + g + b
    }

    readonly property color resolvedStrokeColor: {
        if (isCustomStrokeColor) return Qt.hsva(customStrokeHue, customStrokeSat, customStrokeVal, 1.0)
        if (strokeColorChoice === "black") return "#000000"
        if (strokeColorChoice === "white") return "#ffffff"
        if (strokeColorChoice === "accent") return Theme.accent
        if (strokeColorChoice === "text") return Theme.text
        if (strokeColorChoice === "background") return Theme.background
        if (strokeColorChoice === "color1") return Theme.color1
        if (strokeColorChoice === "color2") return Theme.color2
        if (strokeColorChoice === "color3") return Theme.color3
        if (strokeColorChoice === "color4") return Theme.color4
        if (strokeColorChoice === "color5") return Theme.color5
        if (strokeColorChoice === "color6") return Theme.color6
        if (strokeColorChoice === "color7") return Theme.color7
        if (strokeColorChoice === "color8") return Theme.color8
        if (strokeColorChoice === "color9") return Theme.color9
        if (strokeColorChoice === "color10") return Theme.color10
        if (strokeColorChoice === "color11") return Theme.color11
        if (strokeColorChoice === "color12") return Theme.color12
        if (strokeColorChoice === "color13") return Theme.color13
        if (strokeColorChoice === "color14") return Theme.color14
        if (strokeColorChoice === "color15") return Theme.color15
        return Theme.accent
    }

    function setCustomStrokeFromHex(hexStr) {
        var clean = hexStr.trim()
        if (clean.charAt(0) !== "#") clean = "#" + clean
        if (/^#[0-9A-Fa-f]{6}$/.test(clean)) {
            customStrokeHex = clean
            var r = parseInt(clean.substring(1, 3), 16) / 255.0
            var g = parseInt(clean.substring(3, 5), 16) / 255.0
            var b = parseInt(clean.substring(5, 7), 16) / 255.0
            var max = Math.max(r, g, b), min = Math.min(r, g, b), d = max - min
            var h = 0, s = max === 0 ? 0 : d / max, v = max
            if (max !== min) {
                if (max === r) h = (g - b) / d + (g < b ? 6 : 0)
                else if (max === g) h = (b - r) / d + 2
                else h = (r - g) / d + 4
                h /= 6
            }
            customStrokeHue = h; customStrokeSat = s; customStrokeVal = v
        }
    }

    function updateStrokeHexFromHsv() {
        var c = Qt.hsva(customStrokeHue, customStrokeSat, customStrokeVal, 1.0)
        var r = Math.round(c.r * 255).toString(16).padStart(2, "0")
        var g = Math.round(c.g * 255).toString(16).padStart(2, "0")
        var b = Math.round(c.b * 255).toString(16).padStart(2, "0")
        customStrokeHex = "#" + r + g + b
    }

    readonly property color resolvedShadowColor: {
        if (isCustomShadowColor) return Qt.hsva(customShadowHue, customShadowSat, customShadowVal, customShadowAlpha)
        if (shadowColorChoice === "black") return Qt.rgba(0, 0, 0, customShadowAlpha)
        if (shadowColorChoice === "accent") return Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, customShadowAlpha)
        if (shadowColorChoice === "color1") return Qt.hsva(Theme.color1.hsvHue, Theme.color1.hsvSaturation, Theme.color1.hsvValue, customShadowAlpha)
        if (shadowColorChoice === "color2") return Qt.hsva(Theme.color2.hsvHue, Theme.color2.hsvSaturation, Theme.color2.hsvValue, customShadowAlpha)
        if (shadowColorChoice === "color7") return Qt.hsva(Theme.color7.hsvHue, Theme.color7.hsvSaturation, Theme.color7.hsvValue, customShadowAlpha)
        if (shadowColorChoice === "white") return Qt.rgba(1, 1, 1, customShadowAlpha)
        return Qt.rgba(0, 0, 0, customShadowAlpha)
    }

    function setCustomShadowFromHex(hexStr) {
        var clean = hexStr.trim()
        if (clean.charAt(0) !== "#") clean = "#" + clean
        if (/^#[0-9A-Fa-f]{6}$/.test(clean)) {
            customShadowHex = clean
            var r = parseInt(clean.substring(1, 3), 16) / 255.0
            var g = parseInt(clean.substring(3, 5), 16) / 255.0
            var b = parseInt(clean.substring(5, 7), 16) / 255.0
            var max = Math.max(r, g, b), min = Math.min(r, g, b), d = max - min
            var h = 0, s = max === 0 ? 0 : d / max, v = max
            if (max !== min) {
                if (max === r) h = (g - b) / d + (g < b ? 6 : 0)
                else if (max === g) h = (b - r) / d + 2
                else h = (r - g) / d + 4
                h /= 6
            }
            customShadowHue = h; customShadowSat = s; customShadowVal = v
        }
    }

    function updateShadowHexFromHsv() {
        var c = Qt.hsva(customShadowHue, customShadowSat, customShadowVal, 1.0)
        var r = Math.round(c.r * 255).toString(16).padStart(2, "0")
        var g = Math.round(c.g * 255).toString(16).padStart(2, "0")
        var b = Math.round(c.b * 255).toString(16).padStart(2, "0")
        customShadowHex = "#" + r + g + b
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
    property int activeTab: 0
    property bool isInteracting: false
    property string activeInteractionType: ""
    property bool shiftPressed: false
    property bool ctrlPressed: false

    // ── Feedback y Notificaciones ────────────────────────────────────────────
    property bool saveFeedback: false
    property string saveMsg: "¡Preset guardado!"

    // ═════════════════════════════════════════════════════════════════════════
    // GESTIÓN DE PRESETS (JSON + config/lockscreen.conf)
    // ═════════════════════════════════════════════════════════════════════════

    Process {
        id: listPresetsProc
        property var tempPresets: []
        command: ["bash", "-c", "mkdir -p \"" + root.presetsDir + "\" && find \"" + root.presetsDir + "\" -name \"*.json\" -printf \"%f\\n\" | sed 's/\\.json$//' | grep -v '^default$' | sort"]
        running: false
        onRunningChanged: {
            if (!running) {
                var list = listPresetsProc.tempPresets.slice()
                if (list.indexOf("custom") === -1) {
                    list.unshift("custom")
                }
                root.availablePresets = list
                listPresetsProc.tempPresets = []
            }
        }
        stdout: SplitParser {
            onRead: line => {
                var p = line.trim()
                if (p !== "" && p !== "default") {
                    listPresetsProc.tempPresets.push(p)
                }
            }
        }
    }

    function refreshPresetsList() {
        listPresetsProc.tempPresets = []
        listPresetsProc.running = false
        listPresetsProc.running = true
    }

    // ── Serializar Estado a JSON ──
    function serializeState(presetName) {
        return {
            name: presetName || root.activePresetName,
            objects: root.objects.length > 0 ? root.objects : [root.createObjectByType("clock")]
        }
    }

    // ── Aplicar Objeto JSON ──
    function applyJsonObject(obj) {
        if (!obj) return
        if (obj.objects && Array.isArray(obj.objects) && obj.objects.length > 0) {
            root.objects = obj.objects
        } else {
            var single = createObjectByType("clock", "clock_1", "Reloj Principal", 1)
            if (obj.posX_ratio !== undefined) single.posX_ratio = obj.posX_ratio
            if (obj.posY_ratio !== undefined) single.posY_ratio = obj.posY_ratio
            if (obj.baseWidth !== undefined) single.baseWidth = obj.baseWidth
            if (obj.baseHeight !== undefined) single.baseHeight = obj.baseHeight
            if (obj.scaleX !== undefined) single.scaleX = obj.scaleX
            if (obj.scaleY !== undefined) single.scaleY = obj.scaleY
            if (obj.uniformScale !== undefined) single.uniformScale = obj.uniformScale
            if (obj.rotation !== undefined) single.rotation = obj.rotation
            if (obj.elementOpacity !== undefined) single.elementOpacity = obj.elementOpacity
            if (obj.fontChoice !== undefined) single.fontChoice = obj.fontChoice
            if (obj.useSystemFont !== undefined) single.useSystemFont = obj.useSystemFont
            if (obj.customFontFamily !== undefined) single.customFontFamily = obj.customFontFamily
            if (obj.baseFontSize !== undefined) single.baseFontSize = obj.baseFontSize
            if (obj.timeFormat !== undefined) single.timeFormat = obj.timeFormat
            if (obj.letterSpacing !== undefined) single.letterSpacing = obj.letterSpacing
            if (obj.textColorChoice !== undefined) single.textColorChoice = obj.textColorChoice
            if (obj.isCustomColor !== undefined) single.isCustomColor = obj.isCustomColor
            if (obj.customHex !== undefined) single.customHex = obj.customHex
            if (obj.customHue !== undefined) single.customHue = obj.customHue
            if (obj.customSat !== undefined) single.customSat = obj.customSat
            if (obj.customVal !== undefined) single.customVal = obj.customVal
            if (obj.strokeEnabled !== undefined) single.strokeEnabled = obj.strokeEnabled
            if (obj.strokeWidth !== undefined) single.strokeWidth = obj.strokeWidth
            if (obj.strokeColorChoice !== undefined) single.strokeColorChoice = obj.strokeColorChoice
            if (obj.shadowEnabled !== undefined) single.shadowEnabled = obj.shadowEnabled
            if (obj.shadowOffsetX !== undefined) single.shadowOffsetX = obj.shadowOffsetX
            if (obj.shadowOffsetY !== undefined) single.shadowOffsetY = obj.shadowOffsetY
            if (obj.shadowBlur !== undefined) single.shadowBlur = obj.shadowBlur
            if (obj.shadowColorChoice !== undefined) single.shadowColorChoice = obj.shadowColorChoice
            if (obj.customShadowHex !== undefined) single.customShadowHex = obj.customShadowHex
            if (obj.customShadowAlpha !== undefined) single.customShadowAlpha = obj.customShadowAlpha
            if (obj.blurEnabled !== undefined) single.blurEnabled = obj.blurEnabled
            if (obj.blurAmount !== undefined) single.blurAmount = obj.blurAmount
            if (obj.blurMax !== undefined) single.blurMax = obj.blurMax
            if (obj.glassTintOpacity !== undefined) single.glassTintOpacity = obj.glassTintOpacity
            root.objects = [single]
        }

        if (root.objects.length > 0) {
            root.selectedObjectId = root.objects[0].id
        }
        root.syncFromSelectedObject()
    }

    // ── Cargar Preset desde Archivo JSON ──
    Process {
        id: readPresetProc
        property string presetToLoad: ""
        command: ["bash", "-c", "cat \"" + root.presetsDir + "/$1.json\"", "_", presetToLoad]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                if (text && text.trim() !== "") {
                    try {
                        var parsed = JSON.parse(text)
                        root.applyJsonObject(parsed)
                        root.activePresetName = readPresetProc.presetToLoad
                    } catch (e) {
                        console.warn("[EditorState] Error parseando preset " + readPresetProc.presetToLoad + ":", e)
                    }
                }
            }
        }
    }

    function loadPreset(name) {
        var pName = name || "custom"
        readPresetProc.presetToLoad = pName
        readPresetProc.running = false
        readPresetProc.running = true
    }

    // ── Aplicar Preset como Activo en config/lockscreen.conf ──
    Process {
        id: applyPresetProc
        property string presetToApply: ""
        command: ["bash", "-c", "sed -i 's/^activePreset =.*/activePreset = '\"$1\"'/' \"$2\"", "_", presetToApply, root.lockscreenConfPath]
        running: false
        onRunningChanged: {
            if (!running) {
                root.refreshPresetsList()
            }
        }
    }

    function applyPresetAsActive(name) {
        var pName = name || root.activePresetName || "custom"
        applyPresetProc.presetToApply = pName
        applyPresetProc.running = false
        applyPresetProc.running = true
        root.activePresetName = pName
        LockscreenConfig.activePreset = pName
        root.loadPreset(pName)
        root.saveFeedback = true
        root.saveMsg = "¡Preset '" + pName + "' aplicado como activo!"
        feedbackTimer.restart()
    }

    // ── Guardar Cambios en el Preset Actual ──
    Process {
        id: savePresetProc
        property string pendingJson: ""
        property string targetFile: ""
        property string presetName: ""
        command: ["bash", "-c", "printf '%s' \"$1\" > \"$2\" && sed -i 's/^activePreset =.*/activePreset = '\"$3\"'/' \"$4\"", "_", pendingJson, targetFile, presetName, root.lockscreenConfPath]
        running: false
        onRunningChanged: {
            if (!running) {
                root.refreshPresetsList()
            }
        }
    }

    function saveCurrentPreset(name) {
        var pName = name || root.activePresetName || "custom"
        if (pName === "default") {
            pName = "custom"
        }
        var data = serializeState(pName)
        var jsonStr = JSON.stringify(data, null, 2)
        savePresetProc.targetFile = presetsDir + "/" + pName + ".json"
        savePresetProc.pendingJson = jsonStr
        savePresetProc.presetName = pName
        savePresetProc.running = false
        savePresetProc.running = true
        root.activePresetName = pName
        LockscreenConfig.activePreset = pName

        saveFeedback = true
        saveMsg = "¡Preset '" + pName + "' guardado!"
        feedbackTimer.restart()
    }

    // ── Crear Nuevo Preset Usando 'default.json' Como Base Limpia ──
    Process {
        id: createPresetProc
        property string newPresetName: ""
        command: ["bash", "-c", "cp \"" + root.presetsDir + "/default.json\" \"" + root.presetsDir + "/$1.json\" && sed -i 's/^activePreset =.*/activePreset = '\"$1\"'/' \"$2\"", "_", newPresetName, root.lockscreenConfPath]
        running: false
        onRunningChanged: {
            if (!running) {
                root.refreshPresetsList()
                root.activePresetName = createPresetProc.newPresetName
                LockscreenConfig.activePreset = createPresetProc.newPresetName
                root.loadPreset(createPresetProc.newPresetName)
                root.saveFeedback = true
                root.saveMsg = "¡Preset '" + createPresetProc.newPresetName + "' creado!"
                feedbackTimer.restart()
            }
        }
    }

    function createNewPresetFromDefault(newName) {
        var cleanName = newName.trim().replace(/[^a-zA-Z0-9_-]/g, "_")
        if (cleanName === "" || cleanName === "default") return
        createPresetProc.newPresetName = cleanName
        createPresetProc.running = false
        createPresetProc.running = true
    }

    // ── Eliminar Preset Personalizado ──
    Process {
        id: deletePresetProc
        property string targetFile: ""
        command: ["rm", "-f", targetFile]
        running: false
        onRunningChanged: {
            if (!running) {
                root.refreshPresetsList()
            }
        }
    }

    function deletePreset(name) {
        if (!name || name === "default" || name === "custom") return
        deletePresetProc.targetFile = presetsDir + "/" + name + ".json"
        deletePresetProc.running = false
        deletePresetProc.running = true

        if (root.activePresetName === name) {
            loadPreset("custom")
        }
    }

    Timer {
        id: feedbackTimer
        interval: 2200
        onTriggered: root.saveFeedback = false
    }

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

    // ── Carga Inicial al Completar el Componente ──
    Component.onCompleted: {
        refreshPresetsList()
        var confAct = ""
        try {
            var txt = lockscreenConfFile.text()
            if (txt && txt.trim() !== "") {
                var m = txt.match(/^activePreset\s*=\s*([^\r\n#]+)/m)
                if (m && m[1]) confAct = m[1].trim().replace(/^['"]|['"]$/g, "")
            }
        } catch(e) {}
        var initial = confAct || LockscreenConfig.activePreset || "custom"
        root.activePresetName = initial
        loadPreset(initial)
    }
}
