import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import CripertoShell 1.0
import "widgets"
import "."
import "LockGeometry.js" as LockGeometry
import "LockExprAccess.js" as LockExprAccess

Item {
    id: layerRoot
    anchors.fill: parent

    property var screen: null
    property string screenName: ""
    property real sWidth: (screen && screen.width > 0) ? screen.width : width
    property real sHeight: (screen && screen.height > 0) ? screen.height : height
    property real monitorScaleFactor: 1.0
    property Item wallpaperItem: null
    property string wallpaperPath: ""
    property var editorState: null
    property bool isEditMode: false
    property bool isTestMode: false
    property var context: null
    property bool effectiveParallaxEnabled: false
    property bool elementsReady: true
    property bool isSecondaryArtboard: false
    readonly property bool isWallpaperBlurred: (typeof LockscreenConfig !== "undefined" && LockscreenConfig.blurWallpaper)
    readonly property bool _isLiveWallpaperSource: layerRoot.isEditMode || layerRoot.isTestMode

    readonly property bool hasActiveLiquidGlass: {
        var objs = editorState ? editorState.objects : null
        if (!objs || !objs.length) return false
        for (var i = 0; i < objs.length; ++i) {
            if (objs[i] && objs[i].liquidGlassEnabled) return true
        }
        return false
    }

    function _refreshStaticGlassSource() {
        if (!layerRoot.hasActiveLiquidGlass || LockEnv.gamemodeActive) return
        if (!layerRoot._isLiveWallpaperSource) {
            sharedWallpaperGlassSourceItem.scheduleUpdate()
        }
    }

    ShaderEffectSource {
        id: sharedWallpaperGlassSourceItem
        visible: false
        live: layerRoot.hasActiveLiquidGlass && !LockEnv.gamemodeActive && (layerRoot._isLiveWallpaperSource || !layerRoot.elementsReady)
        mipmap: true
        smooth: true
        sourceItem: layerRoot.wallpaperItem
        sourceRect: layerRoot.wallpaperItem ? Qt.rect(-layerRoot.wallpaperItem.x, -layerRoot.wallpaperItem.y, layerRoot.sWidth, layerRoot.sHeight) : Qt.rect(0, 0, layerRoot.sWidth, layerRoot.sHeight)
        width: layerRoot.sWidth
        height: layerRoot.sHeight
        textureSize: Qt.size(Math.round(layerRoot.sWidth), Math.round(layerRoot.sHeight))
    }
    readonly property var sharedWallpaperGlassSource: sharedWallpaperGlassSourceItem

    Connections {
        target: layerRoot.wallpaperItem
        ignoreUnknownSignals: true
        function onStatusChanged() { layerRoot._refreshStaticGlassSource() }
        function onXChanged() { layerRoot._refreshStaticGlassSource() }
        function onYChanged() { layerRoot._refreshStaticGlassSource() }
        function onWidthChanged() { layerRoot._refreshStaticGlassSource() }
        function onHeightChanged() { layerRoot._refreshStaticGlassSource() }
    }

    onElementsReadyChanged: {
        if (layerRoot.elementsReady) {
            Qt.callLater(layerRoot._refreshStaticGlassSource)
        }
    }

    // Factor de zoom debounced y cuantizado para evitar recrear texturas FBO continuamente en el zoom
    property real targetMaskZoom: 1.0

    Timer {
        id: zoomDebounceTimer
        interval: 90
        repeat: false
        onTriggered: {
            if (!layerRoot.isEditMode || !layerRoot.editorState) {
                if (layerRoot.targetMaskZoom !== 1.0) {
                    layerRoot.targetMaskZoom = 1.0
                }
                return
            }
            var z = layerRoot.editorState.canvasZoom
            if (typeof z !== "number" || isNaN(z) || z <= 0.01) {
                z = 1.0
            }
            var quantized = 1.0
            if (z > 2.0) {
                quantized = 2.5
            } else if (z > 1.5) {
                quantized = 2.0
            } else if (z > 1.1) {
                quantized = 1.5
            } else {
                quantized = 1.0
            }
            if (layerRoot.targetMaskZoom !== quantized) {
                layerRoot.targetMaskZoom = quantized
            }
        }
    }

    Connections {
        target: layerRoot.editorState
        function onCanvasZoomChanged() {
            if (layerRoot.isEditMode) {
                zoomDebounceTimer.restart()
            }
        }
    }

    onEditorStateChanged: {
        if (layerRoot.isEditMode && layerRoot.editorState) {
            zoomDebounceTimer.restart()
        }
    }

    readonly property bool hasSpecificScreenWallpaperMask: {
        var objs = (layerRoot.editorState && layerRoot.editorState.objects) ? layerRoot.editorState.objects : []
        for (var k = 0; k < objs.length; k++) {
            var other = objs[k]
            if (other.type === "wallpaper_mask" && other.visible !== false && other.targetScreen !== "all" && layerRoot.isScreenTargetMatch(other.targetScreen)) {
                return true
            }
        }
        return false
    }

    signal inputClicked()
    signal submitClicked()
    signal actionTriggered(string action)

    opacity: (layerRoot.isEditMode || layerRoot.elementsReady) ? 1.0 : 0.0

    // ─────────────────────────────────────────────────────────────────────────
    // GESTIÓN DE TAP FUERA (onTapOutside - T3.4)
    // ─────────────────────────────────────────────────────────────────────────
    function dispatchTapOutside(gx, gy) {
        if (layerRoot.isEditMode) return
        var count = objectsRepeater.count
        for (var i = 0; i < count; i++) {
            var itemHolder = objectsRepeater.itemAt(i)
            if (!itemHolder) continue
            var loader = itemHolder.itemLoaderRef
            if (!loader || !loader.item) continue
            var w = loader.item
            if (!w || !w.effectiveData) continue
            var actions = w.actionsData
            if (!actions || !actions.onTapOutside || actions.onTapOutside.trim() === "") continue

            if (typeof w.containsPoint === "function" && !w.containsPoint(gx, gy)) {
                LockActions.run(actions.onTapOutside, {
                    elementId: w.effectiveData.id || "",
                    scopeId: w.scopeId || "@",
                    eventName: "onTapOutside",
                    depth: 0
                })
            }
        }
    }

    readonly property bool isInteractivePreview: layerRoot.isEditMode && layerRoot.editorState !== null && (layerRoot.editorState.passwordTestingActive || !layerRoot.editorState.hudVisible)

    MouseArea {
        id: tapOutsideCatcher
        anchors.fill: parent
        z: -99999
        enabled: !layerRoot.isEditMode || layerRoot.isInteractivePreview
        propagateComposedEvents: true
        onClicked: mouse => {
            var winPt = mapToItem(null, mouse.x, mouse.y)
            layerRoot.dispatchTapOutside(winPt.x, winPt.y)
            mouse.accepted = false
        }
    }

    // Coincidencia de pantalla destino para este artboard específico
    function isScreenTargetMatch(targetScreen) {
        var ts = targetScreen ?? "all"
        if (ts === "all") return true
        var screens = Quickshell.screens ?? []
        var isPrimary = (screens.length > 0 && screen === screens[0]) || (screenName !== "" && screens.length > 0 && screens[0] && screenName === screens[0].name)
        if (ts === "primary") return isPrimary
        if (ts === "secondary") {
            if (screens.length > 1) {
                return (screen === screens[1]) || (screenName !== "" && screens[1] && screenName === screens[1].name)
            }
            return isPrimary
        }
        if (screenName !== "" && ts === screenName) return true
        var exists = false
        for (var i = 0; i < screens.length; i++) {
            if (screens[i] && screens[i].name === ts) {
                exists = true
                break
            }
        }
        if (!exists) return isPrimary
        return false
    }

    // Visibilidad del objeto en este artboard
    function isObjectMatchingThisScreen(obj) {
        if (!obj || obj.type === "group") return false
        if (obj.visible === false) return false

        // Si el wallpaper está difuminado, no renderizar wallpaper_mask en modo normal ni test
        if (obj.type === "wallpaper_mask" && layerRoot.isWallpaperBlurred && !layerRoot.isEditMode) return false

        // Si no está en modo edición, ocultar objetos pertenecientes a Formas de Contraseña
        if (!layerRoot.isEditMode) {
            if (obj.isPasswordShapesGroup) return false
            if (obj.groupId && layerRoot.editorState) {
                var cur = layerRoot.editorState.getObjectById(obj.groupId)
                var guardCur = 0
                while (cur && guardCur++ < 64) {
                    if (cur.isPasswordShapesGroup) return false
                    cur = cur.groupId ? layerRoot.editorState.getObjectById(cur.groupId) : null
                }
            }
        }

        // Si pertenece a un grupo, comprobar reglas de grupo ancestros
        var curGid = obj.groupId
        var effectiveFm = "always"
        var hasGroupFm = false
        var targetScreenChecked = false

        var guardGid = 0
        while (curGid && layerRoot.editorState && guardGid++ < 64) {
            var curGrp = layerRoot.editorState.getObjectById(curGid)
            if (!curGrp) break

            var isGrpSel = layerRoot.editorState.selectedObjectId === curGrp.id
            var grpVis = isGrpSel ? (layerRoot.editorState.visible ?? true) : (curGrp.visible !== false)
            if (!grpVis) return false

            var grpTs = isGrpSel ? (layerRoot.editorState.targetScreen ?? "all") : (curGrp.targetScreen ?? "all")
            if (!isScreenTargetMatch(grpTs)) return false
            targetScreenChecked = true

            var curGrpFm = isGrpSel ? (layerRoot.editorState.focusMode ?? "always") : (curGrp.focusMode ?? "always")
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
            var isSelfSel = layerRoot.editorState && layerRoot.editorState.selectedObjectId === obj.id
            effectiveFm = isSelfSel ? (layerRoot.editorState.focusMode ?? "always") : (obj.focusMode ?? "always")
        }

        if (effectiveFm !== "always") {
            if (layerRoot.isEditMode && layerRoot.editorState && layerRoot.editorState.previewFocusFilter !== "realistic") {
                return true
            }
            var isScreenActive = (context && context.activeScreen && layerRoot.screen)
                ? (context.activeScreen === layerRoot.screen || (layerRoot.screenName !== "" && context.activeScreen.name === layerRoot.screenName))
                : false
            if (effectiveFm === "focused_only" && !isScreenActive) return false
            if (effectiveFm === "ambient_only" && isScreenActive) return false
        }

        return true
    }

    function getGroupWorldPos(grp) {
        return LockGeometry.getGroupWorldPos(grp, sWidth, sHeight, editorState, false)
    }

    function getObjectWorldPos(obj) {
        return LockGeometry.getObjectWorldPos(obj, sWidth, sHeight, editorState, false)
    }

    property int wpFeatherCacheRevision: 0

    function resolveWpMaskPath(maskObj) {
        if (!maskObj || maskObj.type !== "wallpaper_mask") return ""
        var modelFromObj = (maskObj.screenModels && maskObj.screenModels[layerRoot.screenName])
            || (maskObj.wallpaperModels && maskObj.wallpaperModels[layerRoot.wallpaperPath])
            || maskObj.maskModelName
        var mName = (typeof WallpaperMaskService !== "undefined" && layerRoot.wallpaperPath !== "")
            ? WallpaperMaskService.getEffectiveModelForWallpaper(layerRoot.wallpaperPath, modelFromObj)
            : (modelFromObj || "birefnet-general")
        var inv = maskObj.invertMask ?? false
        var chokeVal = (maskObj.maskChoke !== undefined && maskObj.maskChoke !== null) ? maskObj.maskChoke : 1.5

        var _v = (typeof WallpaperMaskService !== "undefined") ? WallpaperMaskService.cacheVersion : 0

        var p = (typeof WallpaperMaskService !== "undefined" && layerRoot.wallpaperPath !== "")
            ? WallpaperMaskService.getMaskPath(layerRoot.wallpaperPath, mName, inv, chokeVal)
            : ""
        if (p && p !== "") return (p.indexOf("://") === -1 && p.indexOf("/") === 0) ? ("file://" + p) : p

        if (typeof WallpaperConfig !== "undefined" && layerRoot.screenName !== "") {
            var monMask = WallpaperConfig.getMaskForMonitor(layerRoot.screenName)
            if (monMask && monMask !== "") {
                return (monMask.indexOf("://") === -1 && monMask.indexOf("/") === 0) ? ("file://" + monMask) : monMask
            }
        }
        return ""
    }

    function getSharedWpFeatherSource(maskId) {
        var _rev = layerRoot.wpFeatherCacheRevision
        if (!maskId || maskId === "") return null
        for (var i = 0; i < wpFeatherCacheRepeater.count; i++) {
            var entry = wpFeatherCacheRepeater.itemAt(i)
            if (entry && entry.cacheMaskId === maskId && entry.isCacheReady) {
                return entry.sharedFeatherSource
            }
        }
        return null
    }

    function getWallpaperMaskEffectiveZ(wpMaskObj) {
        if (!wpMaskObj || !layerRoot.editorState || !layerRoot.editorState.objects) return 0
        var maxTargetZ = 0
        var targets = wpMaskObj.maskTargetIds || (wpMaskObj.maskTargetId ? [wpMaskObj.maskTargetId] : [])
        var allTargetIds = {}
        for (var k = 0; k < targets.length; k++) allTargetIds[targets[k]] = true
        for (var i = 0; i < layerRoot.editorState.objects.length; i++) {
            var o = layerRoot.editorState.objects[i]
            if (WidgetRegistry.isGroup(o.type)) continue
            var matched = Boolean(allTargetIds[o.id])
            var curGid = o.groupId
            var guardGid = 0
            while (!matched && curGid && guardGid++ < 64) {
                if (allTargetIds[curGid]) matched = true
                var g = layerRoot.editorState.getObjectById(curGid)
                curGid = g ? g.groupId : null
            }
            if (!matched) continue
            var tz = o.zIndex ?? 1
            if (o.groupId) {
                var parentGrp = layerRoot.editorState.getObjectById(o.groupId)
                if (parentGrp && parentGrp.zIndex !== undefined && parentGrp.zIndex !== null && tz > parentGrp.zIndex) {
                    tz = parentGrp.zIndex
                }
            }
            if (tz > maxTargetZ) maxTargetZ = tz
        }
        return (maxTargetZ > 0) ? (maxTargetZ + 0.05) : (wpMaskObj.zIndex ?? 0)
    }

    // Caché compartida 1-a-1 de blur/feather para wallpaper_mask (mode: 0.0)
    // Evita ejecutar N shaders mask_feather cuando N widgets usan la misma máscara.
    Repeater {
        id: wpFeatherCacheRepeater
        model: (layerRoot.editorState && layerRoot.editorState.objects) ? layerRoot.editorState.objects : []
        onCountChanged: layerRoot.wpFeatherCacheRevision++

        delegate: Item {
            id: wpFeatherEntry
            required property var modelData

            readonly property string cacheMaskId: modelData ? (modelData.id || "") : ""
            readonly property bool isWpMaskObj: Boolean(modelData && modelData.type === "wallpaper_mask" && modelData.isMask === true && modelData.visible !== false && !layerRoot.isWallpaperBlurred)
            readonly property bool matchesScreen: !isWpMaskObj ? false : (layerRoot.isScreenTargetMatch(modelData.targetScreen) || !layerRoot.hasSpecificScreenWallpaperMask)
            readonly property bool hasTargets: Boolean(modelData && ((modelData.maskTargetIds && modelData.maskTargetIds.length > 0) || modelData.maskTargetId))
            readonly property bool isCacheSelected: Boolean(isWpMaskObj && layerRoot.editorState && layerRoot.editorState.selectedObjectId === modelData.id)

            LockPropertyDriver {
                id: cacheDriverMaskFeather
                propName: "maskFeather"
                baseValue: wpFeatherEntry.isCacheSelected ? (layerRoot.editorState.maskFeather ?? 0.0) : ((wpFeatherEntry.modelData && wpFeatherEntry.modelData.maskFeather) ?? 0.0)
                expression: wpFeatherEntry.isWpMaskObj ? LockExprAccess.getExpr("maskFeather", wpFeatherEntry.modelData, layerRoot.editorState, wpFeatherEntry.isCacheSelected) : ""
            }
            readonly property real effFeather: Math.max(0.0, cacheDriverMaskFeather.value)
            readonly property bool isActiveCache: Boolean(isWpMaskObj && matchesScreen && hasTargets && effFeather > 0.5)
            readonly property bool isCacheReady: Boolean(isActiveCache && featherRawImg.status === Image.Ready && featherFxLoader.status === Loader.Ready && featherFxLoader.item !== null)
            property alias sharedFeatherSource: sharedFeatherTex

            onIsCacheReadyChanged: layerRoot.wpFeatherCacheRevision++
            Component.onDestruction: layerRoot.wpFeatherCacheRevision++

            visible: isCacheReady
            enabled: false
            x: 0
            y: 0
            width: Math.round(layerRoot.wallpaperItem ? layerRoot.wallpaperItem.width : layerRoot.sWidth)
            height: Math.round(layerRoot.wallpaperItem ? layerRoot.wallpaperItem.height : layerRoot.sHeight)

            Image {
                id: featherRawImg
                anchors.fill: parent
                visible: false
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: (layerRoot.wallpaperItem && layerRoot.wallpaperItem.sourceSize.width > 0) ? layerRoot.wallpaperItem.sourceSize.width : Math.round(layerRoot.sWidth * 1.5)
                smooth: true
                asynchronous: true
                cache: true
                source: wpFeatherEntry.isActiveCache ? layerRoot.resolveWpMaskPath(wpFeatherEntry.modelData) : ""
            }

            Loader {
                id: featherFxLoader
                anchors.fill: parent
                active: wpFeatherEntry.isActiveCache && featherRawImg.status === Image.Ready
                sourceComponent: Component {
                    LockMaskFeatherEffect {
                        anchors.fill: parent
                        maskItem: featherRawImg
                        featherPx: wpFeatherEntry.effFeather
                        mode: 0.0
                        live: layerRoot._isLiveWallpaperSource
                    }
                }
            }

            ShaderEffectSource {
                id: sharedFeatherTex
                anchors.fill: parent
                visible: false
                hideSource: true
                live: true
                smooth: true
                sourceItem: wpFeatherEntry.isCacheReady ? featherFxLoader.item : null
            }
        }
    }

    function getObjectWorldBounds(obj) {
        if (!obj) return { left: 0, top: 0, right: sWidth, bottom: sHeight }
        if (obj.type === "wallpaper_mask") {
            return { left: 0, top: 0, right: sWidth, bottom: sHeight }
        }
        var isSel = editorState && editorState.selectedObjectId === obj.id
        var pos = getObjectWorldPos(obj)
        var bW = isSel ? editorState.baseWidth : (obj.baseWidth ?? 240)
        var bH = isSel ? editorState.baseHeight : (obj.baseHeight ?? 160)
        var sX = (isSel ? editorState.scaleX : (obj.scaleX ?? 1.0)) * pos.scaleX
        var sY = (isSel ? editorState.scaleY : (obj.scaleY ?? 1.0)) * pos.scaleY
        var uS = isSel ? editorState.uniformScale : (obj.uniformScale ?? 1.0)
        var effW = Math.max(10, bW * Math.abs(sX) * Math.abs(uS))
        var effH = Math.max(10, bH * Math.abs(sY) * Math.abs(uS))
        var diag = Math.ceil(Math.sqrt(effW * effW + effH * effH) / 2) + 20
        return {
            left: pos.x - diag,
            top: pos.y - diag,
            right: pos.x + diag,
            bottom: pos.y + diag
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // COMPONENTE STENCIL DE MÁSCARAS
    // ─────────────────────────────────────────────────────────────────────────
    Component {
        id: maskStencilComp

        Item {
            id: stencilItem
            required property var modelData

            readonly property bool isMaskSelected: editorState ? (editorState.selectedObjectId === modelData.id) : false

            readonly property real sW: layerRoot.sWidth
            readonly property real sH: layerRoot.sHeight

            readonly property bool pFollow: isMaskSelected ? editorState.parallaxFollow : (modelData.parallaxFollow ?? false)
            readonly property real pFactor: isMaskSelected ? editorState.parallaxFactor : (modelData.parallaxFactor ?? 1.0)
            readonly property bool pActive: pFollow && editorState

            readonly property real wZoom: (wallpaperItem && wallpaperItem._imgW > 0 && wallpaperItem._minScale > 0) ? (wallpaperItem.width / (wallpaperItem._imgW * wallpaperItem._minScale)) : 1.0
            readonly property real wParX: wallpaperItem ? (wallpaperItem.x - (wallpaperItem._centerX !== undefined ? wallpaperItem._centerX : 0)) : 0
            readonly property real wParY: wallpaperItem ? (wallpaperItem.y - (wallpaperItem._centerY !== undefined ? wallpaperItem._centerY : 0)) : 0

            readonly property real pScale: pActive ? (1.0 + (wZoom - 1.0) * pFactor) : 1.0

            function getGroupWorldPos(grp) {
                return layerRoot.getGroupWorldPos(grp)
            }

            function getMaskWorldPos() {
                return layerRoot.getObjectWorldPos(modelData)
            }

            readonly property var maskWorldPos: getMaskWorldPos()

            function getExpr(prop) {
                return LockExprAccess.getExpr(prop, modelData, editorState, isMaskSelected)
            }

            LockPropertyDriver {
                id: driverRotation
                propName: "rotation"
                baseValue: (isMaskSelected ? editorState.rotation : (modelData.rotation ?? 0.0)) + stencilItem.maskWorldPos.rot
                expression: stencilItem.getExpr("rotation")
            }
            LockPropertyDriver {
                id: driverScaleX
                propName: "scaleX"
                baseValue: (isMaskSelected ? editorState.scaleX : (modelData.scaleX ?? 1.0)) * stencilItem.maskWorldPos.scaleX
                expression: stencilItem.getExpr("scaleX")
            }
            LockPropertyDriver {
                id: driverScaleY
                propName: "scaleY"
                baseValue: (isMaskSelected ? editorState.scaleY : (modelData.scaleY ?? 1.0)) * stencilItem.maskWorldPos.scaleY
                expression: stencilItem.getExpr("scaleY")
            }
            LockPropertyDriver {
                id: driverUniformScale
                propName: "uniformScale"
                baseValue: isMaskSelected ? editorState.uniformScale : (modelData.uniformScale ?? 1.0)
                expression: stencilItem.getExpr("uniformScale")
            }
            LockPropertyDriver {
                id: driverPosX
                propName: "posX"
                baseValue: stencilItem.maskWorldPos.x
                expression: stencilItem.getExpr("posX")
            }
            LockPropertyDriver {
                id: driverPosY
                propName: "posY"
                baseValue: stencilItem.maskWorldPos.y
                expression: stencilItem.getExpr("posY")
            }

            readonly property real bW: isMaskSelected ? editorState.baseWidth : (modelData.baseWidth ?? 240)
            readonly property real bH: isMaskSelected ? editorState.baseHeight : (modelData.baseHeight ?? 160)
            readonly property real sX: driverScaleX.value
            readonly property real sY: driverScaleY.value
            readonly property real uS: driverUniformScale.value

            readonly property real effMonScale: (modelData && (modelData.responsiveScale ?? true)) ? layerRoot.monitorScaleFactor : 1.0
            readonly property real cW: Math.max(10, bW * sX * uS * pScale * effMonScale)
            readonly property real cH: Math.max(10, bH * sY * uS * pScale * effMonScale)

            readonly property real bPosX: driverPosX.value
            readonly property real bPosY: driverPosY.value

            readonly property real zoomOffsetX: (bPosX - sW / 2) * (wZoom - 1.0)
            readonly property real zoomOffsetY: (bPosY - sH / 2) * (wZoom - 1.0)

            readonly property real effParX: pActive ? ((wParX + zoomOffsetX) * pFactor) : 0
            readonly property real effParY: pActive ? ((wParY + zoomOffsetY) * pFactor) : 0

            readonly property real oPosX: bPosX + effParX
            readonly property real oPosY: bPosY + effParY

            readonly property bool isWpMask: modelData.type === "wallpaper_mask"
            visible: !(isWpMask && layerRoot.isWallpaperBlurred)

            x: isWpMask ? Math.round(wallpaperItem ? wallpaperItem.x : 0) : Math.round(oPosX - cW / 2)
            y: isWpMask ? Math.round(wallpaperItem ? wallpaperItem.y : 0) : Math.round(oPosY - cH / 2)
            width: isWpMask ? Math.round(wallpaperItem ? wallpaperItem.width : sW) : cW
            height: isWpMask ? Math.round(wallpaperItem ? wallpaperItem.height : sH) : cH
            rotation: isWpMask ? 0.0 : driverRotation.value
            transformOrigin: Item.Center
            opacity: isWpMask ? 1.0 : (isMaskSelected ? editorState.elementOpacity : (modelData.elementOpacity ?? 1.0))

            function getAncestorPersp() {
                var px = 0.0
                var py = 0.0
                var dist = 800.0
                var hasDist = false
                var curGid = modelData ? modelData.groupId : null
                var guardGid = 0
                while (curGid && editorState && guardGid++ < 64) {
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
            LockPropertyDriver {
                id: driverMaskFeather
                propName: "maskFeather"
                baseValue: isMaskSelected ? (editorState.maskFeather ?? 0.0) : (modelData.maskFeather ?? 0.0)
                expression: stencilItem.getExpr("maskFeather")
            }
            readonly property real effMaskFeather: Math.max(0.0, driverMaskFeather.value)
            readonly property var sharedFeatherTexSrc: stencilItem.isWpMask ? layerRoot.getSharedWpFeatherSource(stencilItem.modelData ? stencilItem.modelData.id : "") : null
            readonly property bool useSharedFeather: Boolean(stencilItem.isWpMask && stencilItem.effMaskFeather > 0.5 && stencilItem.sharedFeatherTexSrc !== null)

            Image {
                id: wpMaskRawImage
                anchors.fill: parent
                visible: stencilItem.isWpMask && stencilItem.effMaskFeather <= 0.5
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: (layerRoot.wallpaperItem && layerRoot.wallpaperItem.sourceSize.width > 0) ? layerRoot.wallpaperItem.sourceSize.width : Math.round(layerRoot.sWidth * 1.5)
                smooth: true
                asynchronous: true
                cache: true
                source: (stencilItem.isWpMask && !stencilItem.useSharedFeather) ? layerRoot.resolveWpMaskPath(stencilItem.modelData) : ""
            }

            ShaderEffectSource {
                id: sharedFeatherProxy
                anchors.fill: parent
                visible: stencilItem.useSharedFeather
                live: true
                smooth: true
                sourceItem: stencilItem.useSharedFeather ? stencilItem.sharedFeatherTexSrc : null
            }

            Loader {
                anchors.fill: parent
                active: stencilItem.isWpMask && stencilItem.effMaskFeather > 0.5 && !stencilItem.useSharedFeather && wpMaskRawImage.status === Image.Ready
                sourceComponent: Component {
                    LockMaskFeatherEffect {
                        anchors.fill: parent
                        maskItem: wpMaskRawImage
                        featherPx: stencilItem.effMaskFeather
                        mode: 0.0
                        live: layerRoot._isLiveWallpaperSource
                    }
                }
            }

            Component.onCompleted: {
                if (!layerRoot.isEditMode) return
                if (stencilItem.isWpMask && typeof WallpaperMaskService !== "undefined" && layerRoot.wallpaperPath !== "") {
                    var modelFromObj = (stencilItem.modelData.screenModels && stencilItem.modelData.screenModels[layerRoot.screenName])
                        || (stencilItem.modelData.wallpaperModels && stencilItem.modelData.wallpaperModels[layerRoot.wallpaperPath])
                        || stencilItem.modelData.maskModelName
                    var mName = WallpaperMaskService.getEffectiveModelForWallpaper(layerRoot.wallpaperPath, modelFromObj)
                    var inv = stencilItem.modelData.invertMask ?? false
                    var chokeVal = (stencilItem.modelData.maskChoke !== undefined && stencilItem.modelData.maskChoke !== null) ? stencilItem.modelData.maskChoke : 1.5
                    WallpaperMaskService.ensureMask(layerRoot.wallpaperPath, mName, inv, chokeVal, layerRoot.screenName)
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

            readonly property var maskFillGradient: isMaskSelected ? editorState.gradient : (modelData ? (modelData.gradient || null) : null)
            readonly property bool hasMaskFillGradient: Boolean(!stencilItem.isWpMask && stencilItem.maskFillGradient && stencilItem.maskFillGradient.enabled)

            Item {
                id: shapeStencilBody
                anchors.fill: parent
                visible: false

                // Rectangle (Unified Radius)
                Rectangle {
                    anchors.fill: parent
                    visible: stencilItem.sType === "rectangle" && !stencilItem.radIndep
                    color: "#ffffff"
                    radius: stencilItem.radUni
                }

                // Rectangle (Independent Radius)
                Shape {
                    anchors.fill: parent
                    visible: stencilItem.sType === "rectangle" && stencilItem.radIndep
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true
                    smooth: true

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

                // Polygon / Triangle
                Shape {
                    id: stencilPoly
                    anchors.fill: parent
                    visible: (stencilItem.sType === "polygon" || stencilItem.sType === "triangle")
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true
                    smooth: true

                    ShapePath {
                        fillColor: "#ffffff"
                        strokeColor: "transparent"
                        strokeWidth: 0
                        joinStyle: ShapePath.RoundJoin
                        capStyle: ShapePath.RoundCap

                        PathSvg {
                            path: ShapeGeometryUtils.getPolygonSvg(stencilPoly.width, stencilPoly.height, stencilItem.sType === "triangle" ? 3 : stencilItem.polySides, stencilItem.polyRadius)
                        }
                    }
                }

                // Circle / Ring / Arc
                Shape {
                    id: stencilCircle
                    anchors.fill: parent
                    visible: stencilItem.sType === "circle"
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true
                    smooth: true

                    ShapePath {
                        fillColor: "#ffffff"
                        strokeColor: "transparent"
                        strokeWidth: 0

                        PathSvg {
                            path: ShapeGeometryUtils.getCircleArcSvg(stencilCircle.width, stencilCircle.height, stencilItem.cStart, stencilItem.cSweep, stencilItem.cRatio, 0)
                        }
                    }
                }

                // Star
                Shape {
                    id: stencilStar
                    anchors.fill: parent
                    visible: stencilItem.sType === "star"
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true
                    smooth: true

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

            ShaderEffectSource {
                id: shapeStencilTex
                anchors.fill: parent
                visible: !stencilItem.isWpMask && !stencilItem.hasMaskFillGradient
                live: !stencilItem.isWpMask
                sourceItem: shapeStencilBody
                smooth: true
            }

            Loader {
                id: maskFillGradLoader
                anchors.fill: parent
                active: !stencilItem.isWpMask && stencilItem.hasMaskFillGradient
                visible: active
                sourceComponent: Component {
                    LockGradientEffect {
                        anchors.fill: parent
                        source: shapeStencilTex
                        gradientData: stencilItem.maskFillGradient
                    }
                }
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // REPEATER DE ELEMENTOS
    // ─────────────────────────────────────────────────────────────────────────
    Repeater {
        id: objectsRepeater
        model: (layerRoot.editorState && layerRoot.editorState.objects) ? layerRoot.editorState.objects : []

        delegate: Item {
            id: itemContainer
            required property var modelData
            required property int index
            readonly property alias itemLoaderRef: itemLoader

            x: 0
            y: 0
            width: layerRoot.sWidth
            height: layerRoot.sHeight

            Component.onCompleted: {
                if (!layerRoot.isSecondaryArtboard && LockBenchmark.loggingEnabled) {
                    LockBenchmark.log("Widget:" + (layerRoot.screenName || "default"), "Loaded #" + (index + 1) + " [" + modelData.type + "] id: '" + modelData.id + "'" + (modelData.name ? (" ('" + modelData.name + "')") : "") + " (z: " + (modelData.zIndex ?? (index + 1)) + ")")
                }
            }

            readonly property var maskTargetObjs: {
                if (!modelData.isMask) return []
                if (modelData.type === "wallpaper_mask" && layerRoot.isWallpaperBlurred) return []
                var targets = modelData.maskTargetIds || (modelData.maskTargetId ? [modelData.maskTargetId] : [])
                if (!targets || targets.length === 0 || !layerRoot.editorState || !layerRoot.editorState.objects) return []
                var allTargetIds = {}
                for (var t = 0; t < targets.length; t++) {
                    allTargetIds[targets[t]] = true
                }
                var expanded = true
                while (expanded) {
                    expanded = false
                    for (var k = 0; k < layerRoot.editorState.objects.length; k++) {
                        var cand = layerRoot.editorState.objects[k]
                        if (cand.groupId && allTargetIds[cand.groupId] && !allTargetIds[cand.id]) {
                            allTargetIds[cand.id] = true
                            expanded = true
                        }
                    }
                }
                var res = []
                for (var i = 0; i < layerRoot.editorState.objects.length; i++) {
                    if (allTargetIds[layerRoot.editorState.objects[i].id]) {
                        res.push(layerRoot.editorState.objects[i])
                    }
                }
                return res
            }

            readonly property real baseZ: modelData.zIndex ?? (index + 1)
            readonly property real maxActiveWpMaskZ: activeWallpaperMask ? layerRoot.getWallpaperMaskEffectiveZ(activeWallpaperMask) : baseZ

            z: {
                if (modelData.isMask && maskTargetObjs.length > 0) {
                    var maxTargetZ = 0
                    for (var t = 0; t < maskTargetObjs.length; t++) {
                        if (WidgetRegistry.isGroup(maskTargetObjs[t].type)) continue
                        var targetObj = maskTargetObjs[t]
                        var tz = targetObj.zIndex ?? 1
                        if (targetObj.groupId && layerRoot.editorState) {
                            var parentGrp = layerRoot.editorState.getObjectById(targetObj.groupId)
                            if (parentGrp && parentGrp.zIndex !== undefined && parentGrp.zIndex !== null) {
                                if (tz > parentGrp.zIndex) tz = parentGrp.zIndex
                            }
                        }
                        if (tz > maxTargetZ) maxTargetZ = tz
                    }
                    if (maxTargetZ > 0) {
                        return maxTargetZ + 0.05
                    }
                }
                return shouldDisableMaskForLimit ? Math.max(baseZ, maxActiveWpMaskZ + 0.02) : baseZ
            }

            function getEffectiveGroupOpacity(startGroupId) {
                var mult = 1.0
                var curGid = startGroupId
                var guardGid = 0
                while (curGid && layerRoot.editorState && guardGid++ < 64) {
                    var grp = layerRoot.editorState.getObjectById(curGid)
                    if (!grp) break
                    var isSel = layerRoot.editorState.selectedObjectId === grp.id
                    var op = isSel ? (layerRoot.editorState.elementOpacity ?? 1.0) : (grp.elementOpacity ?? 1.0)
                    mult *= op
                    curGid = grp.groupId
                }
                return mult
            }
            readonly property real parentGroupOpacity: (modelData && modelData.groupId)
                ? getEffectiveGroupOpacity(modelData.groupId)
                : 1.0

            readonly property bool isTargetVisible: layerRoot.isObjectMatchingThisScreen(modelData)

            property real visibleFade: isTargetVisible ? 1.0 : 0.0
            Behavior on visibleFade {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
            }

            opacity: visibleFade * parentGroupOpacity
            visible: isTargetVisible || visibleFade > 0.005
            enabled: isTargetVisible

            readonly property var activeMasks: {
                var list = []
                if (!layerRoot.editorState || !layerRoot.editorState.objects || !itemContainer.modelData) return list
                var myId = itemContainer.modelData.id
                var ancestorIds = {}
                var curGid = itemContainer.modelData.groupId
                var guardGid = 0
                while (curGid && layerRoot.editorState && guardGid++ < 64) {
                    ancestorIds[curGid] = true
                    var g = layerRoot.editorState.getObjectById(curGid)
                    curGid = g ? g.groupId : null
                }
                for (var i = 0; i < layerRoot.editorState.objects.length; i++) {
                    var o = layerRoot.editorState.objects[i]
                    if (o.isMask === true && o.visible !== false) {
                        if (o.type === "wallpaper_mask") {
                            if (layerRoot.isWallpaperBlurred) continue
                            // Si no coincide directamente con la pantalla, permitirlo si no hay otra wallpaper_mask específica para esta pantalla
                            if (!layerRoot.isScreenTargetMatch(o.targetScreen)) {
                                if (layerRoot.hasSpecificScreenWallpaperMask) continue
                            }
                        } else {
                            if (!layerRoot.isScreenTargetMatch(o.targetScreen)) continue
                        }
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

            readonly property string depthCutoutMode: {
                if (layerRoot.editorState && layerRoot.editorState.selectedObjectId === itemContainer.modelData.id) {
                    return layerRoot.editorState.depthCutoutMode || "normal"
                }
                if (itemContainer.modelData.depthCutoutMode && itemContainer.modelData.depthCutoutMode !== "normal") {
                    return itemContainer.modelData.depthCutoutMode
                }
                var curGid = itemContainer.modelData.groupId
                var guardGid = 0
                while (curGid && layerRoot.editorState && guardGid++ < 64) {
                    var isSel = layerRoot.editorState.selectedObjectId === curGid
                    var g = layerRoot.editorState.getObjectById(curGid)
                    var gMode = isSel ? layerRoot.editorState.depthCutoutMode : (g ? g.depthCutoutMode : "normal")
                    if (gMode && gMode !== "normal") return gMode
                    curGid = g ? g.groupId : null
                }
                return itemContainer.modelData.depthCutoutMode || "normal"
            }

            readonly property real depthCutoutThreshold: {
                if (layerRoot.editorState && layerRoot.editorState.selectedObjectId === itemContainer.modelData.id) {
                    return (layerRoot.editorState.depthCutoutThreshold !== undefined ? layerRoot.editorState.depthCutoutThreshold : 50) / 100.0
                }
                if (itemContainer.modelData.depthCutoutThreshold !== undefined && itemContainer.modelData.depthCutoutMode && itemContainer.modelData.depthCutoutMode !== "normal") {
                    return itemContainer.modelData.depthCutoutThreshold / 100.0
                }
                var curGid = itemContainer.modelData.groupId
                var guardGid = 0
                while (curGid && layerRoot.editorState && guardGid++ < 64) {
                    var isSel = layerRoot.editorState.selectedObjectId === curGid
                    var g = layerRoot.editorState.getObjectById(curGid)
                    var gThresh = isSel ? layerRoot.editorState.depthCutoutThreshold : (g ? g.depthCutoutThreshold : undefined)
                    if (gThresh !== undefined) return gThresh / 100.0
                    curGid = g ? g.groupId : null
                }
                return (itemContainer.modelData.depthCutoutThreshold !== undefined ? itemContainer.modelData.depthCutoutThreshold : 50) / 100.0
            }

            readonly property var activeWallpaperMask: {
                if (layerRoot.isWallpaperBlurred) return null
                for (var m = 0; m < activeMasks.length; m++) {
                    if (activeMasks[m].type === "wallpaper_mask") {
                        return activeMasks[m]
                    }
                }
                return null
            }

            readonly property real elemCenterX: {
                if (itemLoader.item && itemLoader.item.objPosX !== undefined) return itemLoader.item.objPosX
                var sW = layerRoot.sWidth
                return (itemContainer.modelData.posX_ratio ?? 0.5) * sW
            }
            readonly property real elemCenterY: {
                if (itemLoader.item && itemLoader.item.objPosY !== undefined) return itemLoader.item.objPosY
                var sH = layerRoot.sHeight
                return (itemContainer.modelData.posY_ratio ?? 0.5) * sH
            }
            readonly property real elemWidth: {
                if (itemLoader.item && itemLoader.item.visualGraphicWidth !== undefined) return itemLoader.item.visualGraphicWidth
                if (itemLoader.item && itemLoader.item.contentW !== undefined) return itemLoader.item.contentW
                if (typeof WidgetRegistry !== "undefined") return WidgetRegistry.getVisualGraphicDimensions(itemContainer.modelData).width
                var bw = itemContainer.modelData.activeContentWidth || itemContainer.modelData.baseWidth || 200
                var sx = (itemContainer.modelData.scaleX || 1.0) * (itemContainer.modelData.uniformScale || 1.0)
                return Math.max(10, bw * sx)
            }
            readonly property real elemHeight: {
                if (itemLoader.item && itemLoader.item.visualGraphicHeight !== undefined) return itemLoader.item.visualGraphicHeight
                if (itemLoader.item && itemLoader.item.contentH !== undefined) return itemLoader.item.contentH
                if (typeof WidgetRegistry !== "undefined") return WidgetRegistry.getVisualGraphicDimensions(itemContainer.modelData).height
                var bh = itemContainer.modelData.activeContentHeight || itemContainer.modelData.baseHeight || 100
                var sy = (itemContainer.modelData.scaleY || 1.0) * (itemContainer.modelData.uniformScale || 1.0)
                return Math.max(10, bh * sy)
            }

            readonly property bool isClockTextObj: {
                var t = itemContainer.modelData ? itemContainer.modelData.type : ""
                return !WidgetRegistry.isGroup(t)
                    && !WidgetRegistry.isWallpaperMask(t)
                    && !WidgetRegistry.isMediaArt(t)
                    && !WidgetRegistry.isMediaButton(t)
                    && !WidgetRegistry.isShape(t)
                    && !WidgetRegistry.isBattery(t)
                    && !WidgetRegistry.isMedia(t)
                    && !WidgetRegistry.isPasswordInput(t)
                    && !WidgetRegistry.isPasswordSubmit(t)
                    && !WidgetRegistry.isPowerButton(t)
                    && !WidgetRegistry.isWeatherIcon(t)
            }

            readonly property string activeWpMaskPath: {
                if (layerRoot.isWallpaperBlurred || !activeWallpaperMask || typeof WallpaperMaskService === "undefined") return ""
                var _cv = WallpaperMaskService.cacheVersion
                var modelFromObj = (activeWallpaperMask.screenModels && activeWallpaperMask.screenModels[layerRoot.screenName])
                    || (activeWallpaperMask.wallpaperModels && activeWallpaperMask.wallpaperModels[layerRoot.wallpaperPath])
                    || activeWallpaperMask.maskModelName
                var mName = (layerRoot.wallpaperPath !== "")
                    ? WallpaperMaskService.getEffectiveModelForWallpaper(layerRoot.wallpaperPath, modelFromObj)
                    : (modelFromObj || "birefnet-general")
                var inv = activeWallpaperMask.invertMask ?? false
                var chokeVal = (activeWallpaperMask.maskChoke !== undefined && activeWallpaperMask.maskChoke !== null) ? activeWallpaperMask.maskChoke : 1.5

                var p = (layerRoot.wallpaperPath !== "") ? WallpaperMaskService.getMaskPath(layerRoot.wallpaperPath, mName, inv, chokeVal) : ""
                if (!p || p === "") {
                    if (typeof WallpaperConfig !== "undefined" && layerRoot.screenName !== "") {
                        p = WallpaperConfig.getMaskForMonitor(layerRoot.screenName)
                    }
                }
                if (!p || p === "") {
                    try {
                        if (layerRoot.screenName !== "" && typeof Quickshell.readFile === "function") {
                            var cachedM = Quickshell.readFile(Quickshell.env("HOME") + "/.cache/qs-wallpaper/current_mask_" + layerRoot.screenName)
                            if (cachedM && cachedM.trim() !== "") p = cachedM.trim()
                        }
                    } catch(e) {
                        console.warn("[LockscreenObjectsLayer] Error leyendo current_mask en cache:", e)
                    }
                }
                return p || ""
            }

            readonly property real occlusionRatio: {
                if (!activeWpMaskPath || activeWpMaskPath === "" || typeof WallpaperMaskService === "undefined" || !layerRoot.wallpaperItem || layerRoot.wallpaperItem.width <= 0 || layerRoot.wallpaperItem.height <= 0) return 0.0

                var left = elemCenterX - elemWidth / 2
                var right = elemCenterX + elemWidth / 2
                var top = elemCenterY - elemHeight / 2
                var bottom = elemCenterY + elemHeight / 2

                var u0 = (left - layerRoot.wallpaperItem.x) / layerRoot.wallpaperItem.width
                var u1 = (right - layerRoot.wallpaperItem.x) / layerRoot.wallpaperItem.width
                var v0 = (top - layerRoot.wallpaperItem.y) / layerRoot.wallpaperItem.height
                var v1 = (bottom - layerRoot.wallpaperItem.y) / layerRoot.wallpaperItem.height

                return WallpaperMaskService.getOcclusionRatio(activeWpMaskPath, u0, v0, u1, v1)
            }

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

            readonly property bool isMixedCharSplit: Boolean(isClockTextObj && depthCutoutMode === "limit_50" && activeWallpaperMask !== null && itemLoader.item && itemLoader.item.charDepthMixed)
            readonly property bool isAllCharsOverLimit: isClockTextObj ? Boolean(itemLoader.item && itemLoader.item.charDepthAllOver) : isOccludedOverLimit
            readonly property bool shouldDisableMaskForLimit: (depthCutoutMode === "limit_50" && isAllCharsOverLimit && activeWallpaperMask !== null)

            readonly property var nonWallpaperMasks: {
                var list = []
                for (var i = 0; i < activeMasks.length; i++) {
                    if (activeMasks[i].type !== "wallpaper_mask") {
                        list.push(activeMasks[i])
                    }
                }
                return list
            }
            readonly property bool hasNonWpClippingMask: {
                for (var m = 0; m < nonWallpaperMasks.length; m++) {
                    if (nonWallpaperMasks[m].maskMode === "clipping") return true
                }
                return false
            }

            readonly property var effectiveMasks: shouldDisableMaskForLimit ? nonWallpaperMasks : activeMasks
            readonly property bool isMaskEffectivelyActive: effectiveMasks.length > 0
            readonly property bool hasClippingMask: {
                for (var m = 0; m < effectiveMasks.length; m++) {
                    if (effectiveMasks[m].maskMode === "clipping") return true
                }
                return false
            }
            readonly property bool isOnlyShapeMasks: {
                for (var s = 0; s < effectiveMasks.length; s++) {
                    if (effectiveMasks[s].type === "wallpaper_mask") return false
                }
                return true
            }

            readonly property var targetBounds: layerRoot.getObjectWorldBounds(itemContainer.modelData)
            readonly property var maskDynamicBounds: {
                if (!itemContainer.isMaskEffectivelyActive) {
                    return { left: 0, top: 0, width: layerRoot.sWidth, height: layerRoot.sHeight }
                }

                var minL = targetBounds.left
                var maxR = targetBounds.right
                var minT = targetBounds.top
                var maxB = targetBounds.bottom
                var realDiag = Math.ceil(Math.sqrt(elemWidth * elemWidth + elemHeight * elemHeight) / 2) + 20
                var tcx = (targetBounds.left + targetBounds.right) / 2
                var tcy = (targetBounds.top + targetBounds.bottom) / 2
                if (tcx - realDiag < minL) minL = tcx - realDiag
                if (tcx + realDiag > maxR) maxR = tcx + realDiag
                if (tcy - realDiag < minT) minT = tcy - realDiag
                if (tcy + realDiag > maxB) maxB = tcy + realDiag

                var maxFeatherPad = 0.0
                var masks = itemContainer.effectiveMasks
                for (var i = 0; i < masks.length; i++) {
                    var mb = layerRoot.getObjectWorldBounds(masks[i])
                    if (mb.left < minL) minL = mb.left
                    if (mb.right > maxR) maxR = mb.right
                    if (mb.top < minT) minT = mb.top
                    if (mb.bottom > maxB) maxB = mb.bottom
                    if (masks[i].type === "wallpaper_mask") {
                        var isMSel = layerRoot.editorState && layerRoot.editorState.selectedObjectId === masks[i].id
                        var mf = isMSel ? (layerRoot.editorState.maskFeather ?? 0.0) : (masks[i].maskFeather ?? 0.0)
                        if (mf > maxFeatherPad) maxFeatherPad = mf
                    }
                }

                var pad = 64 + Math.ceil(maxFeatherPad)
                minL -= pad
                minT -= pad
                maxR += pad
                maxB += pad

                var qL = Math.floor(minL / 128.0) * 128.0
                var qT = Math.floor(minT / 128.0) * 128.0
                var qR = Math.ceil(maxR / 128.0) * 128.0
                var qB = Math.ceil(maxB / 128.0) * 128.0

                return {
                    left: qL,
                    top: qT,
                    width: Math.max(128.0, qR - qL),
                    height: Math.max(128.0, qB - qT)
                }
            }
            readonly property real maskBoundsLeft: maskBoundsWrapper.x
            readonly property real maskBoundsTop: maskBoundsWrapper.y
            readonly property real maskBoundsWidth: maskBoundsWrapper.width
            readonly property real maskBoundsHeight: maskBoundsWrapper.height

            Item {
                id: maskBoundsWrapper
                x: itemContainer.isMaskEffectivelyActive ? itemContainer.maskDynamicBounds.left : 0
                y: itemContainer.isMaskEffectivelyActive ? itemContainer.maskDynamicBounds.top : 0
                width: itemContainer.isMaskEffectivelyActive ? itemContainer.maskDynamicBounds.width : layerRoot.sWidth
                height: itemContainer.isMaskEffectivelyActive ? itemContainer.maskDynamicBounds.height : layerRoot.sHeight

                Item {
                    id: maskStencilContainer
                    anchors.fill: parent
                    visible: false
                    layer.enabled: itemContainer.isMaskEffectivelyActive
                    layer.smooth: true
                    layer.textureSize: Qt.size(
                        Math.max(32, Math.ceil(width * layerRoot.targetMaskZoom)),
                        Math.max(32, Math.ceil(height * layerRoot.targetMaskZoom))
                    )

                    Item {
                        x: -maskBoundsWrapper.x
                        y: -maskBoundsWrapper.y
                        width: layerRoot.sWidth
                        height: layerRoot.sHeight

                        Repeater {
                            model: itemContainer.effectiveMasks
                            delegate: maskStencilComp
                        }
                    }
                }

                Item {
                    id: loaderWrapper
                    anchors.fill: parent
                    layer.enabled: itemContainer.isMaskEffectivelyActive
                    layer.smooth: true
                    layer.textureSize: Qt.size(
                        Math.max(32, Math.ceil(width * layerRoot.targetMaskZoom)),
                        Math.max(32, Math.ceil(height * layerRoot.targetMaskZoom))
                    )
                    layer.effect: LockAlphaMaskEffect {
                        maskSource: maskStencilContainer
                        inverted: itemContainer.hasClippingMask ? 0.0 : 1.0
                    }

                    Loader {
                        id: itemLoader
                        x: -maskBoundsWrapper.x
                        y: -maskBoundsWrapper.y
                        width: layerRoot.sWidth
                        height: layerRoot.sHeight
                        active: itemContainer.visible && !WidgetRegistry.isGroup(itemContainer.modelData.type)
                        sourceComponent: {
                            var t = itemContainer.modelData.type
                            if (WidgetRegistry.isGroup(t)) return null
                            if (WidgetRegistry.isWallpaperMask(t)) return (layerRoot.isWallpaperBlurred && !layerRoot.isEditMode) ? null : wallpaperMaskComp
                            if (WidgetRegistry.isMediaArt(t)) return mediaArtComp
                            if (WidgetRegistry.isMediaButton(t)) return mediaButtonComp
                            if (WidgetRegistry.isShape(t)) return shapeComp
                            if (WidgetRegistry.isBattery(t)) return batteryComp
                            if (WidgetRegistry.isMedia(t)) return mediaComp
                            if (WidgetRegistry.isPasswordInput(t)) return passwordInputComp
                            if (WidgetRegistry.isPasswordSubmit(t)) return passwordSubmitComp
                            if (WidgetRegistry.isPowerButton(t)) return powerButtonComp
                            if (WidgetRegistry.isWeatherIcon(t)) return weatherIconComp
                            return clockComp
                        }
                    }
                }
            }

            Component {
                id: wallpaperMaskComp
                Item {
                    id: wpMaskItem
                    anchors.fill: parent
                    clip: true

                    readonly property bool isWpSelected: layerRoot.editorState && layerRoot.editorState.selectedObjectId === itemContainer.modelData.id
                    LockPropertyDriver {
                        id: driverCutoutFeather
                        propName: "maskFeather"
                        baseValue: wpMaskItem.isWpSelected ? (layerRoot.editorState.maskFeather ?? 0.0) : (itemContainer.modelData.maskFeather ?? 0.0)
                        expression: LockExprAccess.getExpr("maskFeather", itemContainer.modelData, layerRoot.editorState, wpMaskItem.isWpSelected)
                    }
                    readonly property real effCutoutFeather: Math.max(0.0, driverCutoutFeather.value)
                    readonly property bool showCutout: !layerRoot.isWallpaperBlurred && (!layerRoot.isEditMode || layerRoot.isSecondaryArtboard) && itemContainer.maskTargetObjs.length > 0

                    Image {
                        id: cutoutLayer
                        visible: wpMaskItem.showCutout && wpMaskItem.effCutoutFeather <= 0.5
                        x: Math.round(layerRoot.wallpaperItem ? layerRoot.wallpaperItem.x : 0)
                        y: Math.round(layerRoot.wallpaperItem ? layerRoot.wallpaperItem.y : 0)
                        width: Math.round(layerRoot.wallpaperItem ? layerRoot.wallpaperItem.width : parent.width)
                        height: Math.round(layerRoot.wallpaperItem ? layerRoot.wallpaperItem.height : parent.height)
                        sourceSize.width: (layerRoot.wallpaperItem && layerRoot.wallpaperItem.sourceSize.width > 0) ? layerRoot.wallpaperItem.sourceSize.width : Math.round(layerRoot.sWidth * 1.5)
                        fillMode: Image.PreserveAspectCrop
                        smooth: true
                        asynchronous: true
                        cache: true
                        opacity: (layerRoot.isEditMode || status === Image.Ready) ? 1.0 : 0.0
                        Behavior on opacity {
                            enabled: !layerRoot.isEditMode && LockEnv.animationsAllowed
                            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                        }
                        source: {
                            if (layerRoot.isWallpaperBlurred || (layerRoot.isEditMode && !layerRoot.isSecondaryArtboard) || layerRoot.wallpaperPath === "") return ""
                            return layerRoot.resolveWpMaskPath(itemContainer.modelData)
                        }
                    }

                    Loader {
                        x: cutoutLayer.x
                        y: cutoutLayer.y
                        width: cutoutLayer.width
                        height: cutoutLayer.height
                        active: wpMaskItem.showCutout && wpMaskItem.effCutoutFeather > 0.5 && cutoutLayer.status === Image.Ready && layerRoot.wallpaperItem !== null
                        sourceComponent: LockMaskFeatherEffect {
                            anchors.fill: parent
                            maskItem: cutoutLayer
                            wallpaperSourceItem: layerRoot.wallpaperItem
                            featherPx: wpMaskItem.effCutoutFeather
                            mode: 1.0
                            live: layerRoot._isLiveWallpaperSource
                        }
                    }

                    Component.onCompleted: {
                        if (!layerRoot.isEditMode || layerRoot.isWallpaperBlurred) return
                        if (typeof WallpaperMaskService !== "undefined" && layerRoot.wallpaperPath !== "") {
                            var modelFromObj = (itemContainer.modelData.screenModels && itemContainer.modelData.screenModels[layerRoot.screenName])
                                || (itemContainer.modelData.wallpaperModels && itemContainer.modelData.wallpaperModels[layerRoot.wallpaperPath])
                                || itemContainer.modelData.maskModelName
                            var mName = WallpaperMaskService.getEffectiveModelForWallpaper(layerRoot.wallpaperPath, modelFromObj)
                            var inv = itemContainer.modelData.invertMask ?? false
                            var chokeVal = (itemContainer.modelData.maskChoke !== undefined && itemContainer.modelData.maskChoke !== null) ? itemContainer.modelData.maskChoke : 1.5
                            WallpaperMaskService.ensureMask(layerRoot.wallpaperPath, mName, inv, chokeVal, layerRoot.screenName)
                        }
                    }

                    Rectangle {
                        visible: layerRoot.isEditMode && !layerRoot.isSecondaryArtboard && layerRoot.editorState && layerRoot.editorState.selectedObjectId === itemContainer.modelData.id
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
                                layer.enabled: parent.visible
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
                    screen: layerRoot.screen
                    shapeData: itemContainer.modelData
                    stateRef: layerRoot.editorState
                    wallpaperItem: layerRoot.wallpaperItem
                    wallpaperPath: layerRoot.wallpaperPath
                    sharedWallpaperGlassSource: layerRoot.sharedWallpaperGlassSource
                    screenWidth: layerRoot.sWidth
                    screenHeight: layerRoot.sHeight
                    monitorScaleFactor: layerRoot.monitorScaleFactor
                    wallpaperParallaxX: layerRoot.wallpaperItem ? (layerRoot.wallpaperItem.x - (layerRoot.wallpaperItem._centerX !== undefined ? layerRoot.wallpaperItem._centerX : 0)) : 0
                    wallpaperParallaxY: layerRoot.wallpaperItem ? (layerRoot.wallpaperItem.y - (layerRoot.wallpaperItem._centerY !== undefined ? layerRoot.wallpaperItem._centerY : 0)) : 0
                    wallpaperZoomFactor: (layerRoot.wallpaperItem && layerRoot.wallpaperItem._imgW > 0 && layerRoot.wallpaperItem._minScale > 0) ? (layerRoot.wallpaperItem.width / (layerRoot.wallpaperItem._imgW * layerRoot.wallpaperItem._minScale)) : 1.0
                    parallaxEnabled: layerRoot.effectiveParallaxEnabled
                    isEditMode: layerRoot.isEditMode
                }
            }

            Component {
                id: batteryComp
                EditableBattery {
                    screen: layerRoot.screen
                    batteryData: itemContainer.modelData
                    stateRef: layerRoot.editorState
                    wallpaperItem: layerRoot.wallpaperItem
                    wallpaperPath: layerRoot.wallpaperPath
                    sharedWallpaperGlassSource: layerRoot.sharedWallpaperGlassSource
                    screenWidth: layerRoot.sWidth
                    screenHeight: layerRoot.sHeight
                    monitorScaleFactor: layerRoot.monitorScaleFactor
                    wallpaperParallaxX: layerRoot.wallpaperItem ? (layerRoot.wallpaperItem.x - (layerRoot.wallpaperItem._centerX !== undefined ? layerRoot.wallpaperItem._centerX : 0)) : 0
                    wallpaperParallaxY: layerRoot.wallpaperItem ? (layerRoot.wallpaperItem.y - (layerRoot.wallpaperItem._centerY !== undefined ? layerRoot.wallpaperItem._centerY : 0)) : 0
                    wallpaperZoomFactor: (layerRoot.wallpaperItem && layerRoot.wallpaperItem._imgW > 0 && layerRoot.wallpaperItem._minScale > 0) ? (layerRoot.wallpaperItem.width / (layerRoot.wallpaperItem._imgW * layerRoot.wallpaperItem._minScale)) : 1.0
                    parallaxEnabled: layerRoot.effectiveParallaxEnabled
                    isEditMode: layerRoot.isEditMode
                }
            }

            Component {
                id: mediaComp
                EditableMedia {
                    screen: layerRoot.screen
                    mediaData: itemContainer.modelData
                    stateRef: layerRoot.editorState
                    wallpaperItem: layerRoot.wallpaperItem
                    wallpaperPath: layerRoot.wallpaperPath
                    sharedWallpaperGlassSource: layerRoot.sharedWallpaperGlassSource
                    screenWidth: layerRoot.sWidth
                    screenHeight: layerRoot.sHeight
                    monitorScaleFactor: layerRoot.monitorScaleFactor
                    wallpaperParallaxX: layerRoot.wallpaperItem ? (layerRoot.wallpaperItem.x - (layerRoot.wallpaperItem._centerX !== undefined ? layerRoot.wallpaperItem._centerX : 0)) : 0
                    wallpaperParallaxY: layerRoot.wallpaperItem ? (layerRoot.wallpaperItem.y - (layerRoot.wallpaperItem._centerY !== undefined ? layerRoot.wallpaperItem._centerY : 0)) : 0
                    wallpaperZoomFactor: (layerRoot.wallpaperItem && layerRoot.wallpaperItem._imgW > 0 && layerRoot.wallpaperItem._minScale > 0) ? (layerRoot.wallpaperItem.width / (layerRoot.wallpaperItem._imgW * layerRoot.wallpaperItem._minScale)) : 1.0
                    parallaxEnabled: layerRoot.effectiveParallaxEnabled
                    isEditMode: layerRoot.isEditMode
                }
            }

            Component {
                id: mediaArtComp
                EditableMediaArt {
                    screen: layerRoot.screen
                    shapeData: itemContainer.modelData
                    stateRef: layerRoot.editorState
                    wallpaperItem: layerRoot.wallpaperItem
                    wallpaperPath: layerRoot.wallpaperPath
                    sharedWallpaperGlassSource: layerRoot.sharedWallpaperGlassSource
                    screenWidth: layerRoot.sWidth
                    screenHeight: layerRoot.sHeight
                    monitorScaleFactor: layerRoot.monitorScaleFactor
                    wallpaperParallaxX: layerRoot.wallpaperItem ? (layerRoot.wallpaperItem.x - (layerRoot.wallpaperItem._centerX !== undefined ? layerRoot.wallpaperItem._centerX : 0)) : 0
                    wallpaperParallaxY: layerRoot.wallpaperItem ? (layerRoot.wallpaperItem.y - (layerRoot.wallpaperItem._centerY !== undefined ? layerRoot.wallpaperItem._centerY : 0)) : 0
                    wallpaperZoomFactor: (layerRoot.wallpaperItem && layerRoot.wallpaperItem._imgW > 0 && layerRoot.wallpaperItem._minScale > 0) ? (layerRoot.wallpaperItem.width / (layerRoot.wallpaperItem._imgW * layerRoot.wallpaperItem._minScale)) : 1.0
                    parallaxEnabled: layerRoot.effectiveParallaxEnabled
                    isEditMode: layerRoot.isEditMode
                }
            }

            Component {
                id: mediaButtonComp
                EditableMediaButton {
                    buttonData: itemContainer.modelData
                    stateRef: layerRoot.editorState
                    sharedWallpaperGlassSource: layerRoot.sharedWallpaperGlassSource
                    screenWidth: layerRoot.sWidth
                    screenHeight: layerRoot.sHeight
                    monitorScaleFactor: layerRoot.monitorScaleFactor
                    wallpaperParallaxX: layerRoot.wallpaperItem ? (layerRoot.wallpaperItem.x - (layerRoot.wallpaperItem._centerX !== undefined ? layerRoot.wallpaperItem._centerX : 0)) : 0
                    wallpaperParallaxY: layerRoot.wallpaperItem ? (layerRoot.wallpaperItem.y - (layerRoot.wallpaperItem._centerY !== undefined ? layerRoot.wallpaperItem._centerY : 0)) : 0
                    wallpaperZoomFactor: (layerRoot.wallpaperItem && layerRoot.wallpaperItem._imgW > 0 && layerRoot.wallpaperItem._minScale > 0) ? (layerRoot.wallpaperItem.width / (layerRoot.wallpaperItem._imgW * layerRoot.wallpaperItem._minScale)) : 1.0
                    parallaxEnabled: layerRoot.effectiveParallaxEnabled
                    isEditMode: layerRoot.isEditMode
                }
            }

            Component {
                id: clockComp
                EditableClock {
                    screen: layerRoot.screen
                    context: layerRoot.context
                    clockData: itemContainer.modelData
                    stateRef: layerRoot.editorState
                    wallpaperItem: layerRoot.wallpaperItem
                    wallpaperPath: layerRoot.wallpaperPath
                    sharedWallpaperGlassSource: layerRoot.sharedWallpaperGlassSource
                    screenWidth: layerRoot.sWidth
                    screenHeight: layerRoot.sHeight
                    monitorScaleFactor: layerRoot.monitorScaleFactor
                    wallpaperParallaxX: layerRoot.wallpaperItem ? (layerRoot.wallpaperItem.x - (layerRoot.wallpaperItem._centerX !== undefined ? layerRoot.wallpaperItem._centerX : 0)) : 0
                    wallpaperParallaxY: layerRoot.wallpaperItem ? (layerRoot.wallpaperItem.y - (layerRoot.wallpaperItem._centerY !== undefined ? layerRoot.wallpaperItem._centerY : 0)) : 0
                    wallpaperZoomFactor: (layerRoot.wallpaperItem && layerRoot.wallpaperItem._imgW > 0 && layerRoot.wallpaperItem._minScale > 0) ? (layerRoot.wallpaperItem.width / (layerRoot.wallpaperItem._imgW * layerRoot.wallpaperItem._minScale)) : 1.0
                    parallaxEnabled: layerRoot.effectiveParallaxEnabled
                    isEditMode: layerRoot.isEditMode
                    activeWallpaperMaskPath: itemContainer.activeWpMaskPath
                    depthCutoutMode: itemContainer.depthCutoutMode
                    depthCutoutThreshold: itemContainer.depthCutoutThreshold
                    charPassMode: itemContainer.isMixedCharSplit ? "under" : "all"
                }
            }

            Component {
                id: passwordInputComp
                EditablePasswordInput {
                    screen: layerRoot.screen
                    context: layerRoot.context
                    passwordData: itemContainer.modelData
                    stateRef: layerRoot.editorState
                    wallpaperItem: layerRoot.wallpaperItem
                    wallpaperPath: layerRoot.wallpaperPath
                    sharedWallpaperGlassSource: layerRoot.sharedWallpaperGlassSource
                    screenWidth: layerRoot.sWidth
                    screenHeight: layerRoot.sHeight
                    monitorScaleFactor: layerRoot.monitorScaleFactor
                    wallpaperParallaxX: layerRoot.wallpaperItem ? (layerRoot.wallpaperItem.x - (layerRoot.wallpaperItem._centerX !== undefined ? layerRoot.wallpaperItem._centerX : 0)) : 0
                    wallpaperParallaxY: layerRoot.wallpaperItem ? (layerRoot.wallpaperItem.y - (layerRoot.wallpaperItem._centerY !== undefined ? layerRoot.wallpaperItem._centerY : 0)) : 0
                    wallpaperZoomFactor: (layerRoot.wallpaperItem && layerRoot.wallpaperItem._imgW > 0 && layerRoot.wallpaperItem._minScale > 0) ? (layerRoot.wallpaperItem.width / (layerRoot.wallpaperItem._imgW * layerRoot.wallpaperItem._minScale)) : 1.0
                    parallaxEnabled: layerRoot.effectiveParallaxEnabled
                    isEditMode: layerRoot.isEditMode
                    onInputClicked: layerRoot.inputClicked()
                }
            }

            Component {
                id: passwordSubmitComp
                EditablePasswordSubmit {
                    screen: layerRoot.screen
                    context: layerRoot.context
                    submitData: itemContainer.modelData
                    stateRef: layerRoot.editorState
                    wallpaperItem: layerRoot.wallpaperItem
                    wallpaperPath: layerRoot.wallpaperPath
                    sharedWallpaperGlassSource: layerRoot.sharedWallpaperGlassSource
                    screenWidth: layerRoot.sWidth
                    screenHeight: layerRoot.sHeight
                    monitorScaleFactor: layerRoot.monitorScaleFactor
                    wallpaperParallaxX: layerRoot.wallpaperItem ? (layerRoot.wallpaperItem.x - (layerRoot.wallpaperItem._centerX !== undefined ? layerRoot.wallpaperItem._centerX : 0)) : 0
                    wallpaperParallaxY: layerRoot.wallpaperItem ? (layerRoot.wallpaperItem.y - (layerRoot.wallpaperItem._centerY !== undefined ? layerRoot.wallpaperItem._centerY : 0)) : 0
                    wallpaperZoomFactor: (layerRoot.wallpaperItem && layerRoot.wallpaperItem._imgW > 0 && layerRoot.wallpaperItem._minScale > 0) ? (layerRoot.wallpaperItem.width / (layerRoot.wallpaperItem._imgW * layerRoot.wallpaperItem._minScale)) : 1.0
                    parallaxEnabled: layerRoot.effectiveParallaxEnabled
                    isEditMode: layerRoot.isEditMode
                    onSubmitClicked: layerRoot.submitClicked()
                }
            }

            Component {
                id: powerButtonComp
                EditablePowerButton {
                    screen: layerRoot.screen
                    context: layerRoot.context
                    buttonData: itemContainer.modelData
                    stateRef: layerRoot.editorState
                    wallpaperItem: layerRoot.wallpaperItem
                    wallpaperPath: layerRoot.wallpaperPath
                    sharedWallpaperGlassSource: layerRoot.sharedWallpaperGlassSource
                    screenWidth: layerRoot.sWidth
                    screenHeight: layerRoot.sHeight
                    monitorScaleFactor: layerRoot.monitorScaleFactor
                    wallpaperParallaxX: layerRoot.wallpaperItem ? (layerRoot.wallpaperItem.x - (layerRoot.wallpaperItem._centerX !== undefined ? layerRoot.wallpaperItem._centerX : 0)) : 0
                    wallpaperParallaxY: layerRoot.wallpaperItem ? (layerRoot.wallpaperItem.y - (layerRoot.wallpaperItem._centerY !== undefined ? layerRoot.wallpaperItem._centerY : 0)) : 0
                    wallpaperZoomFactor: (layerRoot.wallpaperItem && layerRoot.wallpaperItem._imgW > 0 && layerRoot.wallpaperItem._minScale > 0) ? (layerRoot.wallpaperItem.width / (layerRoot.wallpaperItem._imgW * layerRoot.wallpaperItem._minScale)) : 1.0
                    parallaxEnabled: layerRoot.effectiveParallaxEnabled
                    isEditMode: layerRoot.isEditMode
                    onActionTriggered: act => layerRoot.actionTriggered(act)
                }
            }

            Component {
                id: weatherIconComp
                EditableWeatherIcon {
                    screen: layerRoot.screen
                    iconData: itemContainer.modelData
                    stateRef: layerRoot.editorState
                    wallpaperItem: layerRoot.wallpaperItem
                    wallpaperPath: layerRoot.wallpaperPath
                    sharedWallpaperGlassSource: layerRoot.sharedWallpaperGlassSource
                    screenWidth: layerRoot.sWidth
                    screenHeight: layerRoot.sHeight
                    monitorScaleFactor: layerRoot.monitorScaleFactor
                    wallpaperParallaxX: layerRoot.wallpaperItem ? (layerRoot.wallpaperItem.x - (layerRoot.wallpaperItem._centerX !== undefined ? layerRoot.wallpaperItem._centerX : 0)) : 0
                    wallpaperParallaxY: layerRoot.wallpaperItem ? (layerRoot.wallpaperItem.y - (layerRoot.wallpaperItem._centerY !== undefined ? layerRoot.wallpaperItem._centerY : 0)) : 0
                    wallpaperZoomFactor: (layerRoot.wallpaperItem && layerRoot.wallpaperItem._imgW > 0 && layerRoot.wallpaperItem._minScale > 0) ? (layerRoot.wallpaperItem.width / (layerRoot.wallpaperItem._imgW * layerRoot.wallpaperItem._minScale)) : 1.0
                    parallaxEnabled: layerRoot.effectiveParallaxEnabled
                    isEditMode: layerRoot.isEditMode
                }
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // REPEATER DE CARACTERES SOBRE EL LÍMITE (SMART DEPTH POR CARÁCTER)
    // Solo se activa cuando un reloj/texto tiene algunos caracteres sobre el umbral y otros debajo.
    // ─────────────────────────────────────────────────────────────────────────
    Component {
        id: frontCharClockComp
        EditableClock {
            screen: layerRoot.screen
            context: layerRoot.context
            clockData: ({})
            stateRef: layerRoot.editorState
            wallpaperItem: layerRoot.wallpaperItem
            wallpaperPath: layerRoot.wallpaperPath
            sharedWallpaperGlassSource: layerRoot.sharedWallpaperGlassSource
            screenWidth: layerRoot.sWidth
            screenHeight: layerRoot.sHeight
            monitorScaleFactor: layerRoot.monitorScaleFactor
            wallpaperParallaxX: layerRoot.wallpaperItem ? (layerRoot.wallpaperItem.x - (layerRoot.wallpaperItem._centerX !== undefined ? layerRoot.wallpaperItem._centerX : 0)) : 0
            wallpaperParallaxY: layerRoot.wallpaperItem ? (layerRoot.wallpaperItem.y - (layerRoot.wallpaperItem._centerY !== undefined ? layerRoot.wallpaperItem._centerY : 0)) : 0
            wallpaperZoomFactor: (layerRoot.wallpaperItem && layerRoot.wallpaperItem._imgW > 0 && layerRoot.wallpaperItem._minScale > 0) ? (layerRoot.wallpaperItem.width / (layerRoot.wallpaperItem._imgW * layerRoot.wallpaperItem._minScale)) : 1.0
            parallaxEnabled: layerRoot.effectiveParallaxEnabled
            isEditMode: layerRoot.isEditMode
            charPassMode: "over"
            charSplitOverride: null
        }
    }

    Repeater {
        id: frontCharRepeater
        model: (layerRoot.editorState && layerRoot.editorState.objects) ? layerRoot.editorState.objects : []

        delegate: Item {
            id: frontItemContainer
            required property var modelData
            required property int index

            readonly property int _repCount: objectsRepeater.count
            readonly property var baseHolder: (_repCount > index) ? objectsRepeater.itemAt(index) : null
            readonly property bool isActive: Boolean(baseHolder && baseHolder.visible && baseHolder.isMixedCharSplit && baseHolder.itemLoaderRef && baseHolder.itemLoaderRef.item)

            visible: isActive
            enabled: false
            x: 0
            y: 0
            width: layerRoot.sWidth
            height: layerRoot.sHeight
            opacity: baseHolder ? baseHolder.opacity : 1.0
            z: baseHolder ? Math.max(baseHolder.z + 0.01, baseHolder.maxActiveWpMaskZ + 0.02) : (index + 1)

            readonly property bool hasShapeMasks: Boolean(baseHolder && baseHolder.nonWallpaperMasks && baseHolder.nonWallpaperMasks.length > 0)

            Item {
                id: frontMaskBounds
                visible: frontItemContainer.isActive
                x: baseHolder ? baseHolder.maskBoundsLeft : 0
                y: baseHolder ? baseHolder.maskBoundsTop : 0
                width: baseHolder ? baseHolder.maskBoundsWidth : layerRoot.sWidth
                height: baseHolder ? baseHolder.maskBoundsHeight : layerRoot.sHeight

                Item {
                    id: frontStencilContainer
                    anchors.fill: parent
                    visible: false
                    layer.enabled: frontItemContainer.isActive && frontItemContainer.hasShapeMasks
                    layer.smooth: true
                    layer.textureSize: Qt.size(
                        Math.max(32, Math.ceil(width * layerRoot.targetMaskZoom)),
                        Math.max(32, Math.ceil(height * layerRoot.targetMaskZoom))
                    )

                    Item {
                        x: -frontMaskBounds.x
                        y: -frontMaskBounds.y
                        width: layerRoot.sWidth
                        height: layerRoot.sHeight

                        Repeater {
                            model: (frontItemContainer.isActive && frontItemContainer.hasShapeMasks && baseHolder) ? baseHolder.nonWallpaperMasks : []
                            delegate: maskStencilComp
                        }
                    }
                }

                Item {
                    id: frontLoaderWrapper
                    anchors.fill: parent
                    layer.enabled: frontItemContainer.isActive && frontItemContainer.hasShapeMasks
                    layer.smooth: true
                    layer.textureSize: Qt.size(
                        Math.max(32, Math.ceil(width * layerRoot.targetMaskZoom)),
                        Math.max(32, Math.ceil(height * layerRoot.targetMaskZoom))
                    )
                    layer.effect: LockAlphaMaskEffect {
                        maskSource: frontStencilContainer
                        inverted: (baseHolder && baseHolder.hasNonWpClippingMask) ? 0.0 : 1.0
                    }

                    Loader {
                        id: frontCharLoader
                        x: -frontMaskBounds.x
                        y: -frontMaskBounds.y
                        width: layerRoot.sWidth
                        height: layerRoot.sHeight
                        active: frontItemContainer.isActive
                        sourceComponent: frontCharClockComp
                        onLoaded: {
                            if (item) {
                                item.clockData = frontItemContainer.modelData
                                item.charSplitOverride = (baseHolder && baseHolder.itemLoaderRef && baseHolder.itemLoaderRef.item) ? baseHolder.itemLoaderRef.item.charDepthEvaluation : null
                            }
                        }
                        Binding {
                            target: frontCharLoader.item
                            property: "clockData"
                            value: frontItemContainer.modelData
                            when: frontCharLoader.item !== null
                        }
                        Binding {
                            target: frontCharLoader.item
                            property: "charSplitOverride"
                            value: (baseHolder && baseHolder.itemLoaderRef && baseHolder.itemLoaderRef.item) ? baseHolder.itemLoaderRef.item.charDepthEvaluation : null
                            when: frontCharLoader.item !== null
                        }
                    }
                }
            }
        }
    }
}
