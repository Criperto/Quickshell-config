import QtQuick
import Quickshell
import CripertoShell 1.0
import ".."
import "../LockGeometry.js" as LockGeometry
import "SmartSnapEngine.js" as SmartSnapEngine
import "GroupAndHierarchyOps.js" as GroupAndHierarchyOps

Item {
    id: root

    required property var stateRef
    property real screenWidth: parent.width > 0 ? parent.width : 1920
    property real screenHeight: parent.height > 0 ? parent.height : 1080
    property real monitorScaleFactor: 1.0
    property real displayScale: 1.0
    property var screen: null
    property string screenName: ""
    property bool isPrimaryScreen: false
    readonly property bool isDragging: dragBody.pressed || _externalDragging
    property bool _externalDragging: false
    property Item canvasContainer: null
    property int _memberVisualRev: 0
    property var _snapCache: null
    property real _snapCacheW: 0
    property real _snapCacheH: 0

    Component.onCompleted: {
        if (root.stateRef && typeof root.stateRef.registerGizmo === "function") {
            root.stateRef.registerGizmo(root.screenName || "@", root)
        }
    }
    Component.onDestruction: {
        if (root.stateRef && typeof root.stateRef.unregisterGizmo === "function") {
            root.stateRef.unregisterGizmo(root.screenName || "@", root)
        }
    }

    Connections {
        target: root.stateRef
        ignoreUnknownSignals: true
        function onObjectUpdated(updatedIds) {
            if (root.hasMultiSelection || root.isGroupSelected) {
                root._memberVisualRev++
            }
        }
    }

    function invalidateSnapCache() {
        root._snapCache = null
        root._snapCacheW = 0
        root._snapCacheH = 0
    }

    function mapToCanvas(srcItem, mx, my) {
        return srcItem.mapToItem(canvasContainer ? canvasContainer : null, mx, my)
    }

    function findChildAt(canvasX, canvasY, groupId) {
        return GroupAndHierarchyOps.findGroupChildAt(
            root.stateRef ? root.stateRef.objects : [],
            canvasX,
            canvasY,
            groupId,
            root.screenWidth,
            root.screenHeight,
            root.stateRef,
            LockGeometry,
            root.effMonitorScale
        )
    }

    readonly property real zoomLevel: (root.stateRef && root.stateRef.canvasZoom > 0.001) ? root.stateRef.canvasZoom : 1.0
    // Factor de escala inverso para que los controles visuales del gizmo mantengan su tamaño constante e intuitivo en pantalla
    readonly property real gizmoScale: Math.max(0.15, Math.min(1.25, 1.0 / zoomLevel))

    property alias topEdgeMa: topEdgeHandle.edgeMa
    property alias bottomEdgeMa: bottomEdgeHandle.edgeMa
    property alias leftEdgeMa: leftEdgeHandle.edgeMa
    property alias rightEdgeMa: rightEdgeHandle.edgeMa
    property alias tlCornerHandle: tlCornerHandle
    property alias trCornerHandle: trCornerHandle
    property alias brCornerHandle: brCornerHandle
    property alias blCornerHandle: blCornerHandle

    readonly property bool isWallpaperMaskSelected: !hasMultiSelection && !!(stateRef && stateRef.selectedObject && stateRef.selectedObject.type === "wallpaper_mask")
    readonly property bool isMediaTrackInfo: !hasMultiSelection && !!(stateRef && stateRef.selectedObject && (stateRef.selectedObject.type === "media_title" || stateRef.selectedObject.type === "media_artist" || stateRef.selectedObject.type === "media_position" || stateRef.selectedObject.type === "media_duration" || stateRef.selectedObject.type === "date" || stateRef.selectedObject.type === "notif_list" || stateRef.selectedObject.type === "notif_icon"))

    readonly property bool isObjectVisibleHere: {
        if (!root.stateRef || !root.stateRef.selectedObject) return false
        if (root.stateRef.selectedObject.type === "wallpaper_mask") return false
        var obj = root.stateRef.selectedObject
        var ts = obj.targetScreen ?? "all"
        var grp = null
        if (obj.groupId) {
            grp = root.stateRef.getObjectById(obj.groupId)
            if (grp) {
                if (grp.visible === false) return false
                ts = grp.targetScreen ?? "all"
            }
        }
        if (ts !== "all") {
            if (ts === "primary" && !root.isPrimaryScreen) return false
            if (ts === "secondary") {
                var screens = Quickshell.screens ?? []
                if (screens.length > 1) {
                    var isSec = (root.screen === screens[1]) || (root.screenName !== "" && screens[1] && root.screenName === screens[1].name)
                    if (!isSec) return false
                } else if (!root.isPrimaryScreen) {
                    return false
                }
            } else if (ts !== "primary") {
                if (root.screenName !== "" && ts !== root.screenName) return false
            }
        }

        // Regla de enfoque / foco
        var isSelfSel = root.stateRef && root.stateRef.selectedObjectId === obj.id
        var selfFm = isSelfSel ? (root.stateRef.focusMode ?? "always") : (obj.focusMode ?? "always")
        var grpFm = (grp && root.stateRef && root.stateRef.selectedObjectId === grp.id)
            ? (root.stateRef.focusMode ?? "always")
            : (grp ? (grp.focusMode ?? "always") : "always")
        var effectiveFm = (grpFm !== "always") ? grpFm : selfFm

        if (effectiveFm !== "always" && root.stateRef.previewFocusFilter === "realistic") {
            var isCurActive = root.stateRef.activeScreen ? (root.screen === root.stateRef.activeScreen) : root.isPrimaryScreen
            if (effectiveFm === "focused_only" && !isCurActive) return false
            if (effectiveFm === "ambient_only" && isCurActive) return false
        }

        return true
    }

    enabled: !root.isWallpaperMaskSelected && (root.isObjectVisibleHere || root.isDragging) && !(root.stateRef && root.stateRef.spacePressed) && !(root.stateRef && root.stateRef.passwordTestingActive)
    visible: !root.isWallpaperMaskSelected && root.stateRef && root.stateRef.hudVisible && !root.stateRef.passwordTestingActive && root.stateRef.selectedObject !== null && (root.stateRef.objects ? root.stateRef.objects.length > 0 : false) && (root.isObjectVisibleHere || root.isDragging)
    opacity: (visible && root.isObjectVisibleHere && !root.isWallpaperMaskSelected && !(root.stateRef && root.stateRef.passwordTestingActive)) ? 1.0 : 0.0

    Behavior on opacity {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
    }

    property real wallpaperParallaxX: 0
    property real wallpaperParallaxY: 0
    property real wallpaperZoomFactor: 1.0

    // Geometría activa — ajuste exacto 1:1 al contenido real del texto y formas
    readonly property bool isGroupSelected: stateRef && stateRef.selectedObject && stateRef.selectedObject.type === "group"
    readonly property bool isGroupChild: !!(stateRef && stateRef.selectedObject && stateRef.selectedObject.groupId)
    readonly property var parentGroup: (isGroupChild && root.stateRef) ? root.stateRef.getObjectById(root.stateRef.selectedObject.groupId) : null

    function getGroupWorldPos(grp) {
        return LockGeometry.getGroupWorldPos(grp, targetScreenWidth, targetScreenHeight, root.stateRef, false)
    }

    readonly property var parentGroupWorldPos: getGroupWorldPos(parentGroup)

    // Bloqueo de posición (heredado si algún grupo ancestro está bloqueado)
    readonly property bool isCurrentLocked: {
        if (!root.stateRef || !root.stateRef.selectedObject) return false
        if (root.stateRef.selectedObject.locked) return true
        var cur = parentGroup
        var guardCur1 = 0
        while (cur && guardCur1++ < 64) {
            if (cur.locked) return true
            cur = (cur.groupId && root.stateRef) ? root.stateRef.getObjectById(cur.groupId) : null
        }
        return false
    }

    // Parallax heredado de grupo si aplica
    readonly property bool isParentGroupParallax: isGroupChild && parentGroup && (parentGroup.parallaxFollow ?? false)
    readonly property real parentGroupParallaxFactor: isParentGroupParallax ? (parentGroup.parallaxFactor ?? 1.0) : 1.0
    readonly property bool pFollow: isParentGroupParallax || (stateRef ? (stateRef.parallaxFollow ?? false) : false)
    readonly property real pFactor: isParentGroupParallax ? parentGroupParallaxFactor : (stateRef ? (stateRef.parallaxFactor ?? 1.0) : 1.0)
    readonly property real pScale: pFollow ? (1.0 + (wallpaperZoomFactor - 1.0) * pFactor) : 1.0
    readonly property real parentGroupScaleX: parentGroup ? (parentGroup.scaleX ?? 1.0) : 1.0
    readonly property real parentGroupScaleY: parentGroup ? (parentGroup.scaleY ?? 1.0) : 1.0
    readonly property real parentGroupUniformScale: parentGroup ? (parentGroup.uniformScale ?? 1.0) : 1.0
    readonly property real parentGroupRotation: parentGroup ? parentGroupWorldPos.rot : 0.0
    function getAncestorPersp() {
        var px = 0.0
        var py = 0.0
        var dist = 800.0
        var hasDist = false
        var cur = parentGroup
        var guardCur2 = 0
        while (cur && guardCur2++ < 64) {
            var isSel = root.stateRef && root.stateRef.selectedObjectId === cur.id
            px += isSel ? (root.stateRef.perspectiveX ?? 0.0) : (cur.perspectiveX ?? 0.0)
            py += isSel ? (root.stateRef.perspectiveY ?? 0.0) : (cur.perspectiveY ?? 0.0)
            if (!hasDist) {
                dist = isSel ? (root.stateRef.perspectiveDistance ?? 800.0) : (cur.perspectiveDistance ?? 800.0)
                hasDist = true
            }
            cur = (cur.groupId && root.stateRef) ? root.stateRef.getObjectById(cur.groupId) : null
        }
        return { px: px, py: py, dist: dist }
    }
    readonly property var ancestorPersp: getAncestorPersp()
    readonly property real parentGroupPerspX: ancestorPersp.px
    readonly property real parentGroupPerspY: ancestorPersp.py
    readonly property real parentGroupPerspDist: ancestorPersp.dist
    readonly property real effGroupScaleX: parentGroup ? parentGroupWorldPos.scaleX : 1.0
    readonly property real effGroupScaleY: parentGroup ? parentGroupWorldPos.scaleY : 1.0

    readonly property real targetDisplayScale: {
        if (isObjectOnThisScreen) return root.displayScale
        if (stateRef && objectScreen && objectScreen === stateRef.activeScreen && stateRef.isSimulatedViewport) {
            return Math.max(0.5, Math.min(3.0, Number(stateRef.previewScale) || 1.0))
        }
        var _mv = (typeof HyprlandEvents !== "undefined") ? HyprlandEvents.monitorsVersion : 0
        var tName = (objectScreen && objectScreen.name) ? objectScreen.name : ""
        var hMon = (tName !== "" && typeof HyprlandEvents !== "undefined") ? HyprlandEvents.getMonitor(tName) : null
        return LockGeometry.resolveScreenDisplayScale(objectScreen, hMon)
    }

    function getScreenScale(sc) {
        if (!sc) return root.monitorScaleFactor
        var rw = (root.stateRef && root.stateRef.refWidth > 0) ? root.stateRef.refWidth : 1920.0
        var rh = (root.stateRef && root.stateRef.refHeight > 0) ? root.stateRef.refHeight : 1080.0
        var _mv = (typeof HyprlandEvents !== "undefined") ? HyprlandEvents.monitorsVersion : 0
        var sName = sc.name ? sc.name : ""
        var hMon = (sName !== "" && typeof HyprlandEvents !== "undefined") ? HyprlandEvents.getMonitor(sName) : null
        var dpr = (root.stateRef && sc === root.stateRef.activeScreen && root.stateRef.isSimulatedViewport)
            ? Math.max(0.5, Math.min(3.0, Number(root.stateRef.previewScale) || 1.0))
            : LockGeometry.resolveScreenDisplayScale(sc, hMon)
        return LockGeometry.getScreenScaleFactors(sc.width, sc.height, rw, rh, dpr).fitMin
    }

    readonly property bool responsiveScale: {
        if (isGroupSelected) return stateRef.responsiveScale ?? true
        if (isGroupChild && parentGroup) return parentGroup.responsiveScale ?? true
        return stateRef ? (stateRef.responsiveScale ?? true) : true
    }
    readonly property real effMonitorScale: (stateRef && stateRef.selectedObject)
        ? LockGeometry.getEffectiveMonitorScale(stateRef.selectedObject, parentGroup, targetScreenWidth, targetScreenHeight, stateRef, root.targetDisplayScale)
        : (responsiveScale ? LockGeometry.getScreenScaleFactors(targetScreenWidth, targetScreenHeight, (stateRef && stateRef.refWidth > 0) ? stateRef.refWidth : 1920.0, (stateRef && stateRef.refHeight > 0) ? stateRef.refHeight : 1080.0, root.targetDisplayScale).fitMin : 1.0)

    // Resolución de la pantalla asignada al objeto para posicionamiento relativo en lienzo multi-pantalla
    readonly property var objectScreen: {
        if (!stateRef || !stateRef.selectedObject) return root.screen
        var ts = stateRef.selectedObject.targetScreen ?? "all"
        if (ts === "all") {
            return (stateRef.activeScreen) ? stateRef.activeScreen : root.screen
        }
        var screens = Quickshell.screens ?? []
        var primarySc = LockGeometry.resolvePrimaryScreen(screens)
        if (ts === "primary") return primarySc || root.screen
        if (ts === "secondary") {
            for (var s = 0; s < screens.length; s++) {
                if (screens[s] && screens[s] !== primarySc) return screens[s]
            }
            return primarySc || root.screen
        }
        for (var i = 0; i < screens.length; i++) {
            if (screens[i] && screens[i].name === ts) return screens[i]
        }
        return root.screen
    }

    readonly property real screenRelOffsetX: (objectScreen && root.screen && objectScreen !== root.screen) ? (objectScreen.x - root.screen.x) : 0
    readonly property real screenRelOffsetY: (objectScreen && root.screen && objectScreen !== root.screen) ? (objectScreen.y - root.screen.y) : 0
    readonly property bool isObjectOnThisScreen: !objectScreen || objectScreen === root.screen || (root.screenName !== "" && objectScreen.name === root.screenName)
    readonly property real targetScreenWidth: isObjectOnThisScreen ? root.screenWidth : ((objectScreen && objectScreen.width > 0) ? objectScreen.width : root.screenWidth)
    readonly property real targetScreenHeight: isObjectOnThisScreen ? root.screenHeight : ((objectScreen && objectScreen.height > 0) ? objectScreen.height : root.screenHeight)

    readonly property var liveWidget: {
        var _rr = LockElementRegistry.registryRevision
        if (isGroupSelected || hasMultiSelection || !stateRef || !stateRef.selectedObjectId) return null
        return LockElementRegistry.getElement(stateRef.selectedObjectId, root.screenName)
    }
    readonly property bool hasLiveSingleWidget: Boolean(!isGroupSelected && !hasMultiSelection && liveWidget && isObjectOnThisScreen)

    readonly property real localBasePosX: {
        if (!stateRef) return screenRelOffsetX + Math.round(targetScreenWidth / 2)
        if (isGroupChild && parentGroup) {
            var grpX = parentGroupWorldPos.x
            var grpMon = (parentGroupWorldPos.monScale !== undefined) ? parentGroupWorldPos.monScale : root.effMonitorScale
            var unrotX = (stateRef.groupOffsetX ?? 0) * effGroupScaleX * grpMon
            var unrotY = (stateRef.groupOffsetY ?? 0) * effGroupScaleY * grpMon
            var rad = parentGroupRotation * (Math.PI / 180.0)
            var rotX = unrotX * Math.cos(rad) - unrotY * Math.sin(rad)
            return screenRelOffsetX + grpX + Math.round(rotX)
        }
        if (stateRef.selectedObject) {
            var topPos = LockGeometry.resolveTopLevelPos(stateRef.selectedObject, true, targetScreenWidth, targetScreenHeight, stateRef, false)
            return screenRelOffsetX + topPos.x
        }
        return screenRelOffsetX + Math.round((stateRef.posX_ratio ?? 0.5) * targetScreenWidth)
    }
    readonly property real localBasePosY: {
        if (!stateRef) return screenRelOffsetY + Math.round(targetScreenHeight / 2)
        if (isGroupChild && parentGroup) {
            var grpY = parentGroupWorldPos.y
            var grpMon = (parentGroupWorldPos.monScale !== undefined) ? parentGroupWorldPos.monScale : root.effMonitorScale
            var unrotX = (stateRef.groupOffsetX ?? 0) * effGroupScaleX * grpMon
            var unrotY = (stateRef.groupOffsetY ?? 0) * effGroupScaleY * grpMon
            var rad = parentGroupRotation * (Math.PI / 180.0)
            var rotY = unrotX * Math.sin(rad) + unrotY * Math.cos(rad)
            return screenRelOffsetY + grpY + Math.round(rotY)
        }
        if (stateRef.selectedObject) {
            var topPos = LockGeometry.resolveTopLevelPos(stateRef.selectedObject, true, targetScreenWidth, targetScreenHeight, stateRef, false)
            return screenRelOffsetY + topPos.y
        }
        return screenRelOffsetY + Math.round((stateRef.posY_ratio ?? 0.5) * targetScreenHeight)
    }

    readonly property real zoomOffsetX: (localBasePosX - (screenRelOffsetX + targetScreenWidth / 2)) * (wallpaperZoomFactor - 1.0)
    readonly property real zoomOffsetY: (localBasePosY - (screenRelOffsetY + targetScreenHeight / 2)) * (wallpaperZoomFactor - 1.0)

    readonly property real effParallaxX: pFollow ? ((wallpaperParallaxX + zoomOffsetX) * pFactor) : 0
    readonly property real effParallaxY: pFollow ? ((wallpaperParallaxY + zoomOffsetY) * pFactor) : 0

    // Cálculo reactivo automático de los límites de los hijos de un grupo
    readonly property var groupChildrenBounds: {
        if (!isGroupSelected || !stateRef || !stateRef.selectedObject || !stateRef.objects) return null
        var _vr = root._memberVisualRev
        var _rr = LockElementRegistry.registryRevision
        var grpId = stateRef.selectedObject.id
        var count = 0
        var minL = 999999, maxR = -999999, minT = 999999, maxB = -999999
        var minUnscaledL = 999999, maxUnscaledR = -999999, minUnscaledT = 999999, maxUnscaledB = -999999

        var grpScaleX = (stateRef.scaleX ?? 1.0) * (stateRef.uniformScale ?? 1.0)
        var grpScaleY = (stateRef.scaleY ?? 1.0) * (stateRef.uniformScale ?? 1.0)
        var grpRotDeg = stateRef.rotation ?? 0.0
        var grpRotRad = -grpRotDeg * (Math.PI / 180.0)
        var grpMonSafe = Math.max(0.01, pScale * effMonitorScale)

        for (var i = 0; i < stateRef.objects.length; i++) {
            var o = stateRef.objects[i]
            if (o.groupId === grpId) {
                var mLive = root.isObjectOnThisScreen ? LockElementRegistry.getElement(o.id, root.screenName) : null
                if (mLive && o.type !== "group") {
                    var dxW = mLive.objPosX - (localBasePosX + effParallaxX - screenRelOffsetX)
                    var dyW = mLive.objPosY - (localBasePosY + effParallaxY - screenRelOffsetY)
                    var lxW = dxW * Math.cos(grpRotRad) - dyW * Math.sin(grpRotRad)
                    var lyW = dxW * Math.sin(grpRotRad) + dyW * Math.cos(grpRotRad)
                    var sxLocal = lxW / grpMonSafe
                    var syLocal = lyW / grpMonSafe
                    var lw = mLive.visualWidth / grpMonSafe
                    var lh = mLive.visualHeight / grpMonSafe
                    var relRot = ((mLive.objRotation ?? 0.0) - grpRotDeg) * (Math.PI / 180.0)
                    var bbW = Math.abs(lw * Math.cos(relRot)) + Math.abs(lh * Math.sin(relRot))
                    var bbH = Math.abs(lw * Math.sin(relRot)) + Math.abs(lh * Math.cos(relRot))

                    minL = Math.min(minL, sxLocal - bbW / 2)
                    maxR = Math.max(maxR, sxLocal + bbW / 2)
                    minT = Math.min(minT, syLocal - bbH / 2)
                    maxB = Math.max(maxB, syLocal + bbH / 2)

                    var uWLive = lw / Math.max(0.01, grpScaleX)
                    var uHLive = lh / Math.max(0.01, grpScaleY)
                    var uXLive = sxLocal / Math.max(0.01, grpScaleX)
                    var uYLive = syLocal / Math.max(0.01, grpScaleY)
                    minUnscaledL = Math.min(minUnscaledL, uXLive - uWLive / 2)
                    maxUnscaledR = Math.max(maxUnscaledR, uXLive + uWLive / 2)
                    minUnscaledT = Math.min(minUnscaledT, uYLive - uHLive / 2)
                    maxUnscaledB = Math.max(maxUnscaledB, uYLive + uHLive / 2)
                    count++
                    continue
                }

                var offX = o.groupOffsetX ?? 0
                var offY = o.groupOffsetY ?? 0
                var oScaleX = (o.scaleX ?? 1.0) * (o.uniformScale ?? 1.0)
                var oScaleY = (o.scaleY ?? 1.0) * (o.uniformScale ?? 1.0)
                var baseW = 0
                var baseH = 0
                if (o.type === "group") {
                    baseW = (o.groupWidth > 0 ? o.groupWidth : 100) * oScaleX
                    baseH = (o.groupHeight > 0 ? o.groupHeight : 100) * oScaleY
                } else if (o.type === "clock") {
                    var fs = (o.baseFontSize || 110) * oScaleY
                    baseW = (o.activeContentWidth > 0 ? o.activeContentWidth * oScaleX : Math.round(fs * 2.8) * (o.scaleX ?? 1.0))
                    baseH = (o.activeContentHeight > 0 ? o.activeContentHeight * oScaleY : Math.round(fs * 1.05))
                } else {
                    baseW = (o.activeContentWidth > 0 ? o.activeContentWidth : (o.baseWidth || 200)) * oScaleX
                    baseH = (o.activeContentHeight > 0 ? o.activeContentHeight : (o.baseHeight || 100)) * oScaleY
                }

                // Límites sin escala de grupo
                var uLeft = offX - baseW / 2
                var uRight = offX + baseW / 2
                var uTop = offY - baseH / 2
                var uBottom = offY + baseH / 2

                minUnscaledL = Math.min(minUnscaledL, uLeft)
                maxUnscaledR = Math.max(maxUnscaledR, uRight)
                minUnscaledT = Math.min(minUnscaledT, uTop)
                maxUnscaledB = Math.max(maxUnscaledB, uBottom)

                // Límites con escala aplicada
                var scW = baseW * grpScaleX
                var scH = baseH * grpScaleY
                var scOffX = offX * grpScaleX
                var scOffY = offY * grpScaleY

                var sLeft = scOffX - scW / 2
                var sRight = scOffX + scW / 2
                var sTop = scOffY - scH / 2
                var sBottom = scOffY + scH / 2

                minL = Math.min(minL, sLeft)
                maxR = Math.max(maxR, sRight)
                minT = Math.min(minT, sTop)
                maxB = Math.max(maxB, sBottom)

                count++
            }
        }

        if (count === 0) return null

        var pad = 8
        return {
            count: count,
            unscaledW: Math.max(40, (maxUnscaledR - minUnscaledL) + pad * 2),
            unscaledH: Math.max(30, (maxUnscaledB - minUnscaledT) + pad * 2),
            scaledW: Math.max(40, (maxR - minL) + pad * 2 * grpScaleX),
            scaledH: Math.max(30, (maxB - minT) + pad * 2 * grpScaleY),
            centerOffsetX: ((minL + maxR) / 2),
            centerOffsetY: ((minT + maxB) / 2)
        }
    }

    readonly property real effBaseW: (isGroupSelected && groupChildrenBounds)
        ? groupChildrenBounds.unscaledW
        : ((!isGroupSelected && stateRef.activeContentWidth > 0) ? stateRef.activeContentWidth : (stateRef.baseWidth || 320))

    readonly property real effBaseH: (isGroupSelected && groupChildrenBounds)
        ? groupChildrenBounds.unscaledH
        : ((!isGroupSelected && stateRef.activeContentHeight > 0) ? stateRef.activeContentHeight : (stateRef.baseHeight || 130))

    readonly property real curW: (isGroupSelected && groupChildrenBounds)
        ? Math.max(30, groupChildrenBounds.scaledW * pScale * effMonitorScale)
        : (hasLiveSingleWidget
            ? Math.max(4, liveWidget.visualWidth)
            : (isGroupChild
                ? Math.max(30, effBaseW * stateRef.scaleX * stateRef.uniformScale * effGroupScaleX * pScale * effMonitorScale)
                : Math.max(30, effBaseW * stateRef.scaleX * stateRef.uniformScale * pScale * effMonitorScale)))

    readonly property real curH: (isGroupSelected && groupChildrenBounds)
        ? Math.max(30, groupChildrenBounds.scaledH * pScale * effMonitorScale)
        : (hasLiveSingleWidget
            ? Math.max(4, liveWidget.visualHeight)
            : (isGroupChild
                ? Math.max(30, effBaseH * stateRef.scaleY * stateRef.uniformScale * effGroupScaleY * pScale * effMonitorScale)
                : Math.max(30, effBaseH * stateRef.scaleY * stateRef.uniformScale * pScale * effMonitorScale)))

    readonly property bool hasMultiSelection: stateRef && stateRef.selectedObjectIds && stateRef.selectedObjectIds.length > 1

    readonly property var multiSelectionBounds: {
        if (!hasMultiSelection || !stateRef.objects) return null
        var minL = 999999, maxR = -999999, minT = 999999, maxB = -999999
        var sW = root.screenWidth, sH = root.screenHeight
        var count = 0

        for (var i = 0; i < stateRef.objects.length; i++) {
            var o = stateRef.objects[i]
            if (stateRef.selectedObjectIds.indexOf(o.id) === -1) continue
            if (o.type === "wallpaper_mask") continue

            var b = _getObjectBounds(o, sW, sH)

            minL = Math.min(minL, b.left)
            maxR = Math.max(maxR, b.right)
            minT = Math.min(minT, b.top)
            maxB = Math.max(maxB, b.bottom)
            count++
        }

        if (count <= 1 || minL >= maxR || minT >= maxB) return null
        return {
            x: minL,
            y: minT,
            w: maxR - minL,
            h: maxB - minT
        }
    }

    readonly property real groupRotCenterOffsetX: {
        if (!isGroupSelected || !groupChildrenBounds) return 0
        var rad = (root.stateRef ? (root.stateRef.rotation ?? 0.0) : 0.0) * (Math.PI / 180.0)
        var ox = groupChildrenBounds.centerOffsetX * pScale * effMonitorScale
        var oy = groupChildrenBounds.centerOffsetY * pScale * effMonitorScale
        return ox * Math.cos(rad) - oy * Math.sin(rad)
    }
    readonly property real groupRotCenterOffsetY: {
        if (!isGroupSelected || !groupChildrenBounds) return 0
        var rad = (root.stateRef ? (root.stateRef.rotation ?? 0.0) : 0.0) * (Math.PI / 180.0)
        var ox = groupChildrenBounds.centerOffsetX * pScale * effMonitorScale
        var oy = groupChildrenBounds.centerOffsetY * pScale * effMonitorScale
        return ox * Math.sin(rad) + oy * Math.cos(rad)
    }

    readonly property real currentPivotX: (stateRef && stateRef.pivotX !== undefined) ? stateRef.pivotX : 0.5
    readonly property real currentPivotY: (stateRef && stateRef.pivotY !== undefined) ? stateRef.pivotY : 0.5
    readonly property var visualCenterPos: LockGeometry.anchorToVisualCenter(
        localBasePosX, localBasePosY,
        currentPivotX, currentPivotY,
        curW, curH,
        (stateRef ? (stateRef.rotation ?? 0.0) : 0.0) + (parentGroup ? parentGroupRotation : 0.0)
    )

    // Posición del contenedor (Top-Left del bounding box centrado en posX/posY con parallax o envolvente multi-selección/grupo)
    x: (hasMultiSelection && multiSelectionBounds)
        ? Math.round(multiSelectionBounds.x + effParallaxX)
        : (isGroupSelected && groupChildrenBounds)
            ? Math.round((localBasePosX + effParallaxX + groupRotCenterOffsetX) - curW / 2)
            : (hasLiveSingleWidget
                ? Math.round((screenRelOffsetX + liveWidget.objPosX) - curW / 2)
                : Math.round((visualCenterPos.x + effParallaxX) - curW / 2))

    y: (hasMultiSelection && multiSelectionBounds)
        ? Math.round(multiSelectionBounds.y + effParallaxY)
        : (isGroupSelected && groupChildrenBounds)
            ? Math.round((localBasePosY + effParallaxY + groupRotCenterOffsetY) - curH / 2)
            : (hasLiveSingleWidget
                ? Math.round((screenRelOffsetY + liveWidget.objPosY) - curH / 2)
                : Math.round((visualCenterPos.y + effParallaxY) - curH / 2))

    readonly property real gizmoPerspX: hasMultiSelection ? 0.0 : ((stateRef ? (stateRef.perspectiveX ?? 0.0) : 0.0) + (parentGroup ? parentGroupPerspX : 0.0))
    readonly property real gizmoPerspY: hasMultiSelection ? 0.0 : ((stateRef ? (stateRef.perspectiveY ?? 0.0) : 0.0) + (parentGroup ? parentGroupPerspY : 0.0))
    readonly property real gizmoPerspDist: parentGroup ? parentGroupPerspDist : (stateRef ? (stateRef.perspectiveDistance ?? 800.0) : 800.0)

    width: (hasMultiSelection && multiSelectionBounds) ? Math.max(30, multiSelectionBounds.w) : curW
    height: (hasMultiSelection && multiSelectionBounds) ? Math.max(30, multiSelectionBounds.h) : curH
    rotation: hasMultiSelection ? 0 : (hasLiveSingleWidget ? liveWidget.objRotation : ((stateRef ? (stateRef.rotation ?? 0.0) : 0.0) + (parentGroup ? parentGroupRotation : 0.0)))
    transformOrigin: Item.Center

    transform: PerspectiveTransform {
        originX: root.width * root.currentPivotX
        originY: root.height * root.currentPivotY
        perspX: root.gizmoPerspX
        perspY: root.gizmoPerspY
        focalDistance: root.gizmoPerspDist
    }

    function _getObjectBounds(obj, sW, sH) {
        return SmartSnapEngine.getObjectBounds(obj, sW, sH, stateRef, LockGeometry)
    }

    function _ensureSnapCache(sW, sH) {
        if (!root._snapCache || root._snapCacheW !== sW || root._snapCacheH !== sH) {
            var selIds = root.stateRef ? root.stateRef.selectedObjectIds : []
            var objs = root.stateRef ? root.stateRef.objects : []
            root._snapCache = SmartSnapEngine.buildSnapCache(objs, selIds, sW, sH, root.stateRef, LockGeometry)
            root._snapCacheW = sW
            root._snapCacheH = sH
        }
        return root._snapCache
    }

    function checkSnapping(rawX, rawY, w, h) {
        var sW = w || root.screenWidth
        var sH = h || root.screenHeight
        var cache = root._ensureSnapCache(sW, sH)
        var res = SmartSnapEngine.checkSnapping(rawX, rawY, sW, sH, root.curW, root.curH, stateRef, LockGeometry, cache)
        stateRef.snappedCenterX = res.flags.centerX
        stateRef.snappedCenterY = res.flags.centerY
        stateRef.snappedThirdLeft = res.flags.thirdLeft
        stateRef.snappedThirdRight = res.flags.thirdRight
        stateRef.snappedThirdTop = res.flags.thirdTop
        stateRef.snappedThirdBottom = res.flags.thirdBottom
        stateRef.activeSmartGuides = res.guides
        stateRef.dragSpacingInfo = res.spacings
        return { x: res.x, y: res.y }
    }

    function computeDragSpacing(cx, cy, myW, myH, selIds, sW, sH) {
        var cache = root._ensureSnapCache(sW, sH)
        stateRef.dragSpacingInfo = SmartSnapEngine.computeDragSpacing(cx, cy, myW, myH, selIds, sW, sH, stateRef, LockGeometry, cache)
    }

    function clearSnapFlags() {
        stateRef.snappedCenterX = false
        stateRef.snappedCenterY = false
        stateRef.snappedThirdLeft = false
        stateRef.snappedThirdRight = false
        stateRef.snappedThirdTop = false
        stateRef.snappedThirdBottom = false
        stateRef.activeSmartGuides = []
        stateRef.dragSpacingInfo = []
    }

    // Borde / caja del gizmo
    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.color: stateRef.isInteracting
            ? Theme.accent
            : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
        border.width: Math.max(0.2, (stateRef.isInteracting ? 1.8 : 1.0) * root.gizmoScale)
        radius: Math.max(1, Math.round(4 * root.gizmoScale))
    }

    function beginExternalDrag(canvasX, canvasY) {
        if (!root.visible || !root.stateRef || !root.stateRef.selectedObject) return
        root._externalDragging = true
        dragBody.beginDragAtCanvas(canvasX, canvasY, true)
    }

    function moveExternalDrag(canvasX, canvasY) {
        if (!root._externalDragging) return
        dragBody.stepDragToCanvas(canvasX, canvasY)
    }

    function endExternalDrag() {
        if (!root._externalDragging) return
        root._externalDragging = false
        dragBody.finishDrag(false)
    }

    function cancelExternalDrag() {
        if (!root._externalDragging) return
        root._externalDragging = false
        dragBody.cancelDrag()
    }

    // Marcos de miembros individuales durante selección múltiple o selección de grupo
    Repeater {
        model: root.hasMultiSelection
            ? root.stateRef.selectedObjectIds
            : (root.isGroupSelected ? (void (root.stateRef ? root.stateRef.metaRevision : 0), (root.stateRef.objects ? root.stateRef.objects.filter(function(o) { return o.groupId === root.stateRef.selectedObject.id }).map(function(o) { return o.id }) : [])) : [])
        delegate: Item {
            id: memberHighlight
            required property string modelData
            readonly property var mObj: {
                var _vr = root._memberVisualRev
                return root.stateRef ? root.stateRef.getObjectById(modelData) : null
            }
            readonly property var mLive: {
                var _rr = LockElementRegistry.registryRevision
                if (!root.isObjectOnThisScreen || !mObj || mObj.type === "group") return null
                return LockElementRegistry.getElement(modelData, root.screenName)
            }
            visible: mObj !== null

            readonly property real grpScaleX: root.isGroupSelected ? (root.stateRef.scaleX * root.stateRef.uniformScale) : 1.0
            readonly property real grpScaleY: root.isGroupSelected ? (root.stateRef.scaleY * root.stateRef.uniformScale) : 1.0
            readonly property var _mWorld: (!root.isGroupSelected && mObj && root.stateRef)
                ? LockGeometry.getObjectWorldPos(mObj, root.targetScreenWidth, root.targetScreenHeight, root.stateRef, false)
                : null
            readonly property real _mMonScale: (!root.isGroupSelected && mObj && root.stateRef)
                ? LockGeometry.getEffectiveMonitorScale(mObj, mObj.groupId ? root.stateRef.getObjectById(mObj.groupId) : null, root.targetScreenWidth, root.targetScreenHeight, root.stateRef)
                : 1.0

            readonly property real _liveRelX: {
                if (!mLive) return 0
                if (!root.isGroupSelected) return mLive.objPosX + root.screenRelOffsetX
                var vx = (mLive.objPosX + root.screenRelOffsetX) - (root.x + root.width / 2)
                var vy = (mLive.objPosY + root.screenRelOffsetY) - (root.y + root.height / 2)
                var r = -(root.rotation ?? 0.0) * (Math.PI / 180.0)
                return root.width / 2 + (vx * Math.cos(r) - vy * Math.sin(r))
            }
            readonly property real _liveRelY: {
                if (!mLive) return 0
                if (!root.isGroupSelected) return mLive.objPosY + root.screenRelOffsetY
                var vx = (mLive.objPosX + root.screenRelOffsetX) - (root.x + root.width / 2)
                var vy = (mLive.objPosY + root.screenRelOffsetY) - (root.y + root.height / 2)
                var r = -(root.rotation ?? 0.0) * (Math.PI / 180.0)
                return root.height / 2 + (vx * Math.sin(r) + vy * Math.cos(r))
            }

            readonly property real mOx: mLive
                ? Math.round(_liveRelX)
                : (mObj
                    ? (root.isGroupSelected
                        ? Math.round(root.width / 2 + ((mObj.groupOffsetX ?? 0) * grpScaleX - (root.groupChildrenBounds ? root.groupChildrenBounds.centerOffsetX : 0)) * root.pScale * root.effMonitorScale)
                        : (_mWorld ? (_mWorld.x + root.screenRelOffsetX) : Math.round((mObj.posX_ratio ?? 0.5) * root.targetScreenWidth + root.screenRelOffsetX)))
                    : 0)
            readonly property real mOy: mLive
                ? Math.round(_liveRelY)
                : (mObj
                    ? (root.isGroupSelected
                        ? Math.round(root.height / 2 + ((mObj.groupOffsetY ?? 0) * grpScaleY - (root.groupChildrenBounds ? root.groupChildrenBounds.centerOffsetY : 0)) * root.pScale * root.effMonitorScale)
                        : (_mWorld ? (_mWorld.y + root.screenRelOffsetY) : Math.round((mObj.posY_ratio ?? 0.5) * root.targetScreenHeight + root.screenRelOffsetY)))
                    : 0)
            readonly property real mOw: mLive
                ? Math.max(4, mLive.visualWidth)
                : (mObj
                    ? ((mObj.type === "group" ? (mObj.groupWidth || 200) : Math.max(30, (mObj.activeContentWidth > 0 ? mObj.activeContentWidth : (mObj.baseWidth || 320)) * (mObj.scaleX || 1.0) * (mObj.uniformScale || 1.0))) * grpScaleX * (root.isGroupSelected ? root.pScale * root.effMonitorScale : _mMonScale))
                    : 30)
            readonly property real mOh: mLive
                ? Math.max(4, mLive.visualHeight)
                : (mObj
                    ? ((mObj.type === "group" ? (mObj.groupHeight || 200) : Math.max(30, (mObj.activeContentHeight > 0 ? mObj.activeContentHeight : (mObj.baseHeight || 130)) * (mObj.scaleY || 1.0) * (mObj.uniformScale || 1.0))) * grpScaleY * (root.isGroupSelected ? root.pScale * root.effMonitorScale : _mMonScale))
                    : 30)

            x: Math.round(root.isGroupSelected ? (mOx - mOw / 2) : ((mOx - mOw / 2) - root.x))
            y: Math.round(root.isGroupSelected ? (mOy - mOh / 2) : ((mOy - mOh / 2) - root.y))
            width: Math.round(mOw)
            height: Math.round(mOh)
            rotation: mLive
                ? (root.isGroupSelected ? ((mLive.objRotation ?? 0.0) - (root.rotation ?? 0.0)) : (mLive.objRotation ?? 0.0))
                : (mObj ? (mObj.rotation ?? 0.0) : 0)
            transformOrigin: Item.Center

            Rectangle {
                anchors.fill: parent
                color: "transparent"
                border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, root.isGroupSelected ? 0.28 : 0.40)
                border.width: Math.max(0.2, 1.0 * root.gizmoScale)
                radius: Math.max(1, Math.round(3 * root.gizmoScale))
            }
        }
    }

    // 1. CUERPO DE ARRASTRE CENTRAL (Move Position)
    MouseArea {
        id: dragBody
        z: 5
        anchors.centerIn: parent
        width: Math.max(24, parent.width - Math.min(12, Math.max(0, Math.round(parent.width * 0.14))))
        height: Math.max(24, parent.height - Math.min(12, Math.max(0, Math.round(parent.height * 0.14))))
        cursorShape: (pressed || root._externalDragging) ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        preventStealing: true

        property real startMouseX: 0
        property real startMouseY: 0
        property real startPosX: 0
        property real startPosY: 0
        property var startPositions: ({})
        property bool hasDragged: false
        property bool _suppressNextRelease: false
        property string _pendingDrillChildId: ""

        function beginDragAtCanvas(cx, cy, forceStarted) {
            hasDragged = Boolean(forceStarted)
            _suppressNextRelease = false
            root.invalidateSnapCache()
            startMouseX = cx
            startMouseY = cy
            startPosX = root.localBasePosX
            startPosY = root.localBasePosY
            root.stateRef.beginTransaction(I18n.t("lockscreen.editor.actions.move", "Move element"))
            root.stateRef.isInteracting = true
            root.stateRef.activeInteractionType = "drag"

            // Guardar posiciones iniciales de todos los objetos seleccionados
            var sp = {}
            if (root.stateRef.selectedObjectIds && root.stateRef.selectedObjectIds.length > 1) {
                for (var i = 0; i < root.stateRef.objects.length; i++) {
                    var o = root.stateRef.objects[i]
                    if (root.stateRef.selectedObjectIds.indexOf(o.id) !== -1 && o.type !== "wallpaper_mask") {
                        sp[o.id] = {
                            x: o.posX_ratio ?? 0.5,
                            y: o.posY_ratio ?? 0.5,
                            groupOffsetX: o.groupOffsetX ?? 0,
                            groupOffsetY: o.groupOffsetY ?? 0,
                            anchorOffsetX: o.anchorOffsetX ?? 0,
                            anchorOffsetY: o.anchorOffsetY ?? 0
                        }
                    }
                }
            }
            startPositions = sp
        }

        function stepDragToCanvas(cx, cy) {
            var dx = cx - startMouseX
            var dy = cy - startMouseY
            if (!hasDragged && (Math.abs(dx) > 3 || Math.abs(dy) > 3)) {
                hasDragged = true
                _pendingDrillChildId = ""
                if (root.stateRef && typeof root.stateRef.clearPendingGroupAutoSelect === "function") {
                    root.stateRef.clearPendingGroupAutoSelect()
                }
            }
            if (!hasDragged) return

            var rawX = startPosX + dx
            var rawY = startPosY + dy

            // Global compositor coordinates
            var originX = (root.screen && root.screen.x !== undefined) ? root.screen.x : 0
            var originY = (root.screen && root.screen.y !== undefined) ? root.screen.y : 0
            var globalX = originX + rawX
            var globalY = originY + rawY

            // Find screen containing (globalX, globalY)
            var targetScreen = root.screen
            if (root.stateRef && root.stateRef.isSimulatedViewport && rawX >= 0 && rawX <= root.screenWidth && rawY >= 0 && rawY <= root.screenHeight) {
                targetScreen = root.screen
            } else if (Quickshell.screens && Quickshell.screens.length > 0) {
                targetScreen = Quickshell.screens[0]
                var minDistanceSq = Number.MAX_VALUE
                for (var sIdx = 0; sIdx < Quickshell.screens.length; sIdx++) {
                    var sc = Quickshell.screens[sIdx]
                    if (globalX >= sc.x && globalX < (sc.x + sc.width) &&
                        globalY >= sc.y && globalY < (sc.y + sc.height)) {
                        targetScreen = sc
                        minDistanceSq = 0
                        break
                    }
                    var cxClamp = Math.max(sc.x, Math.min(sc.x + sc.width, globalX))
                    var cyClamp = Math.max(sc.y, Math.min(sc.y + sc.height, globalY))
                    var dSq = (globalX - cxClamp) * (globalX - cxClamp) + (globalY - cyClamp) * (globalY - cyClamp)
                    if (dSq < minDistanceSq) {
                        minDistanceSq = dSq
                        targetScreen = sc
                    }
                }
            }

            var sameAsRootScreen = !targetScreen || targetScreen === root.screen || (root.screenName !== "" && targetScreen.name === root.screenName)
            var tWidth = sameAsRootScreen ? root.screenWidth : ((targetScreen && targetScreen.width > 0) ? targetScreen.width : root.screenWidth)
            var tHeight = sameAsRootScreen ? root.screenHeight : ((targetScreen && targetScreen.height > 0) ? targetScreen.height : root.screenHeight)
            var tOriginX = sameAsRootScreen ? originX : ((targetScreen && targetScreen.x !== undefined) ? targetScreen.x : originX)
            var tOriginY = sameAsRootScreen ? originY : ((targetScreen && targetScreen.y !== undefined) ? targetScreen.y : originY)

            var localX = globalX - tOriginX
            var localY = globalY - tOriginY

            var cPos = LockGeometry.anchorToVisualCenter(localX, localY, root.currentPivotX, root.currentPivotY, root.curW, root.curH, root.rotation)
            var snapped = root.checkSnapping(cPos.x, cPos.y, tWidth, tHeight)
            var anc = LockGeometry.visualCenterToAnchor(snapped.x, snapped.y, root.currentPivotX, root.currentPivotY, root.curW, root.curH, root.rotation)
            var newX = Math.round(anc.x)
            var newY = Math.round(anc.y)

            var newRatioX = Number((newX / tWidth).toFixed(4))
            var newRatioY = Number((newY / tHeight).toFixed(4))

            var primarySc = LockGeometry.resolvePrimaryScreen(Quickshell.screens ?? [])
            var isPrimary = Boolean(primarySc && targetScreen === primarySc)
            var targetScreenId = isPrimary ? "primary" : (targetScreen ? (targetScreen.name || "primary") : "primary")
            var targetScreenDesc = isPrimary ? "" : (targetScreen ? (targetScreen.description || targetScreen.model || "") : "")

            if (targetScreen && root.stateRef.activeScreen !== targetScreen) {
                root.stateRef.setActiveScreenDirectly(targetScreen)
            }

            if (root.stateRef.selectedObject) {
                var curTs = root.stateRef.selectedObject.targetScreen ?? "all"
                if (curTs !== "all" && curTs !== targetScreenId) {
                    root.stateRef.selectedObject.targetScreen = targetScreenId
                    root.stateRef.selectedObject.targetScreenDesc = targetScreenDesc
                    root.stateRef.targetScreen = targetScreenId
                    root.stateRef.targetScreenDesc = targetScreenDesc
                    if (root.stateRef.selectedObject.type === "group") {
                        for (var cIdx = 0; cIdx < root.stateRef.objects.length; cIdx++) {
                            if (root.stateRef.objects[cIdx].groupId === root.stateRef.selectedObject.id) {
                                root.stateRef.objects[cIdx].targetScreen = targetScreenId
                                root.stateRef.objects[cIdx].targetScreenDesc = targetScreenDesc
                            }
                        }
                    }
                }
                if (root.stateRef.selectedObject.groupId) {
                    var pGrp = root.stateRef.getObjectById(root.stateRef.selectedObject.groupId)
                    if (pGrp) {
                        var pPos = root.getGroupWorldPos(pGrp)
                        var pGrpX = pPos.x
                        var pGrpY = pPos.y
                        var pMonScale = (pPos.monScale !== undefined && pPos.monScale > 0.001) ? pPos.monScale : 1.0
                        var pScaleX = (pPos.scaleX <= 0.001 ? 1.0 : pPos.scaleX) * pMonScale
                        var pScaleY = (pPos.scaleY <= 0.001 ? 1.0 : pPos.scaleY) * pMonScale
                        var diffX = newX - pGrpX
                        var diffY = newY - pGrpY
                        var pRotRad = (pPos.rot ?? 0.0) * (Math.PI / 180.0)
                        var unrotDiffX = diffX * Math.cos(pRotRad) + diffY * Math.sin(pRotRad)
                        var unrotDiffY = -diffX * Math.sin(pRotRad) + diffY * Math.cos(pRotRad)
                        var newOffX = Math.round(unrotDiffX / pScaleX)
                        var newOffY = Math.round(unrotDiffY / pScaleY)
                        root.stateRef.selectedObject.groupOffsetX = newOffX
                        root.stateRef.selectedObject.groupOffsetY = newOffY
                        root.stateRef.groupOffsetX = newOffX
                        root.stateRef.groupOffsetY = newOffY
                    }
                } else if (root.stateRef.selectedObject.positionMode === "anchor") {
                    var topMon = Math.max(0.01, LockGeometry.getEffectiveMonitorScale(root.stateRef.selectedObject, null, tWidth, tHeight, root.stateRef))
                    var ancOff = LockGeometry.computeAnchorOffsetsFromPos(newX, newY, root.stateRef.selectedObject.anchorX, root.stateRef.selectedObject.anchorY, tWidth, tHeight, topMon)
                    root.stateRef.selectedObject.anchorOffsetX = ancOff.x
                    root.stateRef.selectedObject.anchorOffsetY = ancOff.y
                    root.stateRef.anchorOffsetX = ancOff.x
                    root.stateRef.anchorOffsetY = ancOff.y
                }
                root.stateRef.selectedObject.posX_ratio = newRatioX
                root.stateRef.selectedObject.posY_ratio = newRatioY
                if (root.stateRef.selectedObject.type === "group") {
                    var grpMon = Math.max(0.01, LockGeometry.getEffectiveMonitorScale(root.stateRef.selectedObject, null, tWidth, tHeight, root.stateRef))
                    var grpRotRad = (root.stateRef.selectedObject.rotation ?? 0.0) * (Math.PI / 180.0)
                    var grpScX = (root.stateRef.selectedObject.scaleX ?? 1.0) * (root.stateRef.selectedObject.uniformScale ?? 1.0) * grpMon
                    var grpScY = (root.stateRef.selectedObject.scaleY ?? 1.0) * (root.stateRef.selectedObject.uniformScale ?? 1.0) * grpMon
                    for (var cIdx = 0; cIdx < root.stateRef.objects.length; cIdx++) {
                        var chObj = root.stateRef.objects[cIdx]
                        if (chObj.groupId === root.stateRef.selectedObject.id) {
                            var unX = (chObj.groupOffsetX ?? 0) * grpScX
                            var unY = (chObj.groupOffsetY ?? 0) * grpScY
                            var cAbsX = newX + (unX * Math.cos(grpRotRad) - unY * Math.sin(grpRotRad))
                            var cAbsY = newY + (unX * Math.sin(grpRotRad) + unY * Math.cos(grpRotRad))
                            chObj.posX_ratio = Number((cAbsX / tWidth).toFixed(4))
                            chObj.posY_ratio = Number((cAbsY / tHeight).toFixed(4))
                        }
                    }
                }
            }
            if (typeof root.stateRef.setDragScreenPosition === "function") {
                var effSW = root.stateRef.screenWidth > 0 ? root.stateRef.screenWidth : tWidth
                var effSH = root.stateRef.screenHeight > 0 ? root.stateRef.screenHeight : tHeight
                root.stateRef.setDragScreenPosition(
                    Math.round(newRatioX * effSW),
                    Math.round(newRatioY * effSH),
                    newRatioX,
                    newRatioY
                )
            } else {
                root.stateRef.posX = Math.round(newRatioX * root.stateRef.screenWidth)
                root.stateRef.posY = Math.round(newRatioY * root.stateRef.screenHeight)
            }

            // Mover los demás objetos seleccionados proporcionalmente sin reconstruir objects[]
            if (root.stateRef.selectedObjectIds && root.stateRef.selectedObjectIds.length > 1 && startPositions) {
                var deltaRatioX = (newX - startPosX) / tWidth
                var deltaRatioY = (newY - startPosY) / tHeight
                var deltaPxX = dx
                var deltaPxY = dy
                var objsRef = root.stateRef.objects
                var dirtyMultiIds = []
                for (var i = 0; i < objsRef.length; i++) {
                    var oItem = objsRef[i]
                    var oId = oItem.id
                    if (oId !== root.stateRef.selectedObjectId && oItem.type !== "wallpaper_mask" && startPositions[oId]) {
                        var curTsMulti = oItem.targetScreen ?? "all"
                        if (curTsMulti !== "all" && curTsMulti !== targetScreenId) {
                            oItem.targetScreen = targetScreenId
                        }
                        if (oItem.groupId) {
                            var mGrp = root.stateRef.getObjectById(oItem.groupId)
                            var mMon = Math.max(0.01, LockGeometry.getEffectiveMonitorScale(oItem, mGrp, tWidth, tHeight, root.stateRef))
                            var mScX = mGrp ? ((mGrp.scaleX ?? 1.0) * (mGrp.uniformScale ?? 1.0) * mMon) : mMon
                            var mScY = mGrp ? ((mGrp.scaleY ?? 1.0) * (mGrp.uniformScale ?? 1.0) * mMon) : mMon
                            oItem.groupOffsetX = Math.round(startPositions[oId].groupOffsetX + deltaPxX / Math.max(0.01, mScX))
                            oItem.groupOffsetY = Math.round(startPositions[oId].groupOffsetY + deltaPxY / Math.max(0.01, mScY))
                        } else if (oItem.positionMode === "anchor") {
                            var topMonMulti = Math.max(0.01, LockGeometry.getEffectiveMonitorScale(oItem, null, tWidth, tHeight, root.stateRef))
                            oItem.anchorOffsetX = Number(((startPositions[oId].anchorOffsetX ?? 0) + (deltaRatioX * tWidth) / topMonMulti).toFixed(1))
                            oItem.anchorOffsetY = Number(((startPositions[oId].anchorOffsetY ?? 0) + (deltaRatioY * tHeight) / topMonMulti).toFixed(1))
                        }
                        oItem.posX_ratio = Number((startPositions[oId].x + deltaRatioX).toFixed(4))
                        oItem.posY_ratio = Number((startPositions[oId].y + deltaRatioY).toFixed(4))
                        dirtyMultiIds.push(oId)
                    }
                }
                if (dirtyMultiIds.length > 0 && typeof root.stateRef.notifyObjectUpdated === "function") {
                    root.stateRef.notifyObjectUpdated(dirtyMultiIds, false, true)
                }
            }
        }

        function finishDrag(allowPendingDrill) {
            if (_suppressNextRelease) {
                _suppressNextRelease = false
                _pendingDrillChildId = ""
                root.invalidateSnapCache()
                return
            }
            var didDrag = hasDragged
            var drillId = _pendingDrillChildId
            hasDragged = false
            _pendingDrillChildId = ""
            root.stateRef.isInteracting = false
            root.stateRef.activeInteractionType = ""
            root.clearSnapFlags()
            root.stateRef.dragSpacingInfo = []
            root.invalidateSnapCache()
            startPositions = {}

            if (!didDrag && allowPendingDrill && drillId !== "") {
                root.stateRef.cancelTransaction()
                root.stateRef.selectObject(drillId, false)
                root.stateRef.requestEditorFocus()
                return
            }
            if (!didDrag) {
                root.stateRef.cancelTransaction()
                root.stateRef.requestEditorFocus()
                return
            }

            var affectedGids = {}
            if (root.stateRef.selectedObject && root.stateRef.selectedObject.groupId) {
                affectedGids[root.stateRef.selectedObject.groupId] = true
            }
            if (root.stateRef.selectedObjectIds) {
                for (var s = 0; s < root.stateRef.selectedObjectIds.length; s++) {
                    var so = root.stateRef.getObjectById(root.stateRef.selectedObjectIds[s])
                    if (so && so.groupId) affectedGids[so.groupId] = true
                }
            }
            for (var gid in affectedGids) {
                root.stateRef.recalculateGroupBounds(gid)
            }
            if (root.isGroupSelected && root.stateRef.selectedObject && typeof root.stateRef.notifyObjectUpdated === "function") {
                var movedChildren = []
                for (var ci = 0; ci < root.stateRef.objects.length; ci++) {
                    if (root.stateRef.objects[ci].groupId === root.stateRef.selectedObject.id) {
                        movedChildren.push(root.stateRef.objects[ci].id)
                    }
                }
                if (movedChildren.length > 0) root.stateRef.notifyObjectUpdated(movedChildren, false, true)
            }
            root.stateRef.commitObjectsNow()
            root.stateRef.endTransaction()
            root.stateRef.requestEditorFocus()
        }

        function cancelDrag() {
            _suppressNextRelease = false
            hasDragged = false
            _pendingDrillChildId = ""
            root.invalidateSnapCache()
            root.stateRef.isInteracting = false
            root.stateRef.activeInteractionType = ""
            root.clearSnapFlags()
            root.stateRef.dragSpacingInfo = []
            startPositions = {}
            root.stateRef.cancelTransaction()
        }

        onPressed: mouse => {
            _pendingDrillChildId = ""
            if (root.stateRef) root.stateRef.requestEditorFocus()
            if (mouse.button === Qt.MiddleButton || (root.stateRef && root.stateRef.spacePressed)) {
                mouse.accepted = false
                return
            }
            if (mouse.button === Qt.RightButton) {
                if (root.stateRef) {
                    var rgp = mapToItem(null, mouse.x, mouse.y)
                    root.stateRef.showContextMenu(rgp.x, rgp.y, root.stateRef.selectedObjectId)
                }
                mouse.accepted = true
                return
            }
            if ((mouse.modifiers & Qt.ShiftModifier) || (root.stateRef && root.stateRef.shiftPressed)) {
                if (root.stateRef && root.stateRef.selectedObjectId) {
                    root.stateRef.selectObject(root.stateRef.selectedObjectId, true)
                    mouse.accepted = true
                    return
                }
            }
            var gp = root.mapToCanvas(dragBody, mouse.x, mouse.y)
            // Guardar posible drill-down sin abortar un drag inmediato sobre el grupo
            if (root.isGroupSelected && root.stateRef && root.stateRef.selectedObject && typeof root.stateRef.consumePendingGroupDoubleClick === "function") {
                var pendingChildId = root.stateRef.consumePendingGroupDoubleClick(root.stateRef.selectedObject.id, gp.x, gp.y)
                if (pendingChildId !== "") {
                    var drillChild = root.findChildAt(gp.x, gp.y, root.stateRef.selectedObject.id)
                    var pObj = !drillChild ? root.stateRef.getObjectById(pendingChildId) : null
                    _pendingDrillChildId = drillChild ? drillChild.id : ((pObj && pObj.groupId === root.stateRef.selectedObject.id) ? pendingChildId : "")
                }
            }
            beginDragAtCanvas(gp.x, gp.y, false)
        }

        onPositionChanged: mouse => {
            if (pressed) {
                var gp = root.mapToCanvas(dragBody, mouse.x, mouse.y)
                stepDragToCanvas(gp.x, gp.y)
            }
        }

        onDoubleClicked: mouse => {
            if (_suppressNextRelease) {
                mouse.accepted = true
                return
            }
            if (mouse.button !== Qt.LeftButton) return
            if (root.isGroupSelected && root.stateRef && root.stateRef.selectedObject) {
                var gp = root.mapToCanvas(dragBody, mouse.x, mouse.y)
                var clickedChild = root.findChildAt(gp.x, gp.y, root.stateRef.selectedObject.id)
                if (clickedChild) {
                    _pendingDrillChildId = ""
                    root.stateRef.isInteracting = false
                    root.stateRef.activeInteractionType = ""
                    root.clearSnapFlags()
                    root.stateRef.dragSpacingInfo = []
                    root.invalidateSnapCache()
                    startPositions = {}
                    hasDragged = false
                    _suppressNextRelease = true
                    root.stateRef.cancelTransaction()
                    root.stateRef.selectObject(clickedChild.id, false)
                    root.stateRef.requestEditorFocus()
                    mouse.accepted = true
                }
            }
        }

        onReleased: mouse => finishDrag(mouse && mouse.button === Qt.LeftButton)
        onCanceled: cancelDrag()
    }

    // 2. tiradores laterales (estiramiento / deformación independiente)

    function restoreEdgeCenterPosition(origRatioX, origRatioY, origGOffX, origGOffY) {
        if (root.isGroupChild && root.parentGroup) {
            if (root.stateRef.selectedObject) {
                root.stateRef.selectedObject.groupOffsetX = origGOffX
                root.stateRef.selectedObject.groupOffsetY = origGOffY
            }
            root.stateRef.groupOffsetX = origGOffX
            root.stateRef.groupOffsetY = origGOffY
        }
        var targetSW = root.targetScreenWidth > 0 ? root.targetScreenWidth : ((root.stateRef && root.stateRef.screenWidth > 0) ? root.stateRef.screenWidth : root.screenWidth)
        var targetSH = root.targetScreenHeight > 0 ? root.targetScreenHeight : ((root.stateRef && root.stateRef.screenHeight > 0) ? root.stateRef.screenHeight : root.screenHeight)
        var restoredPxX = Math.round(origRatioX * targetSW)
        var restoredPxY = Math.round(origRatioY * targetSH)
        if (!root.isGroupChild && root.stateRef.selectedObject && (root.stateRef.selectedObject.positionMode ?? "ratio") === "anchor") {
            var rMon = Math.max(0.01, root.effMonitorScale)
            var rOff = LockGeometry.computeAnchorOffsetsFromPos(restoredPxX, restoredPxY, root.stateRef.selectedObject.anchorX, root.stateRef.selectedObject.anchorY, targetSW, targetSH, rMon)
            root.stateRef.selectedObject.anchorOffsetX = rOff.x
            root.stateRef.selectedObject.anchorOffsetY = rOff.y
            root.stateRef.anchorOffsetX = rOff.x
            root.stateRef.anchorOffsetY = rOff.y
        }
        if (root.stateRef.selectedObject) {
            root.stateRef.selectedObject.posX_ratio = Number(origRatioX.toFixed(4))
            root.stateRef.selectedObject.posY_ratio = Number(origRatioY.toFixed(4))
        }
        root.stateRef.posX_ratio = Number(origRatioX.toFixed(4))
        root.stateRef.posY_ratio = Number(origRatioY.toFixed(4))
        root.stateRef.posX = restoredPxX
        root.stateRef.posY = restoredPxY
    }

    function applyEdgeCenterShift(origRatioX, origRatioY, origGOffX, origGOffY, localShiftX, localShiftY, rotRad) {
        var deltaScreenX = localShiftX * Math.cos(rotRad) - localShiftY * Math.sin(rotRad)
        var deltaScreenY = localShiftX * Math.sin(rotRad) + localShiftY * Math.cos(rotRad)
        var targetSW = root.targetScreenWidth > 0 ? root.targetScreenWidth : ((root.stateRef && root.stateRef.screenWidth > 0) ? root.stateRef.screenWidth : root.screenWidth)
        var targetSH = root.targetScreenHeight > 0 ? root.targetScreenHeight : ((root.stateRef && root.stateRef.screenHeight > 0) ? root.stateRef.screenHeight : root.screenHeight)

        if (root.isGroupChild && root.parentGroup) {
            var pRotRad = root.parentGroupRotation * (Math.PI / 180.0)
            var unrotDiffX = deltaScreenX * Math.cos(pRotRad) + deltaScreenY * Math.sin(pRotRad)
            var unrotDiffY = -deltaScreenX * Math.sin(pRotRad) + deltaScreenY * Math.cos(pRotRad)

            var gMon = (parentGroupWorldPos && parentGroupWorldPos.monScale > 0.001) ? parentGroupWorldPos.monScale : Math.max(0.01, root.effMonitorScale)
            var gScaleX = (root.effGroupScaleX > 0.001 ? root.effGroupScaleX : 1.0) * gMon
            var gScaleY = (root.effGroupScaleY > 0.001 ? root.effGroupScaleY : 1.0) * gMon

            var newOffX = Math.round(origGOffX + unrotDiffX / gScaleX)
            var newOffY = Math.round(origGOffY + unrotDiffY / gScaleY)

            if (root.stateRef.selectedObject) {
                root.stateRef.selectedObject.groupOffsetX = newOffX
                root.stateRef.selectedObject.groupOffsetY = newOffY
            }
            root.stateRef.groupOffsetX = newOffX
            root.stateRef.groupOffsetY = newOffY
        }

        var startPxX = origRatioX * targetSW
        var startPxY = origRatioY * targetSH
        var newPxX = startPxX + deltaScreenX
        var newPxY = startPxY + deltaScreenY
        var newRatioX = newPxX / (targetSW > 0 ? targetSW : 1.0)
        var newRatioY = newPxY / (targetSH > 0 ? targetSH : 1.0)

        newRatioX = Math.max(-5.0, Math.min(5.0, newRatioX))
        newRatioY = Math.max(-5.0, Math.min(5.0, newRatioY))

        if (!root.isGroupChild && root.stateRef.selectedObject && (root.stateRef.selectedObject.positionMode ?? "ratio") === "anchor") {
            var aMon = Math.max(0.01, root.effMonitorScale)
            var aOff = LockGeometry.computeAnchorOffsetsFromPos(newPxX, newPxY, root.stateRef.selectedObject.anchorX, root.stateRef.selectedObject.anchorY, targetSW, targetSH, aMon)
            root.stateRef.selectedObject.anchorOffsetX = aOff.x
            root.stateRef.selectedObject.anchorOffsetY = aOff.y
            root.stateRef.anchorOffsetX = aOff.x
            root.stateRef.anchorOffsetY = aOff.y
        }

        if (root.stateRef.selectedObject) {
            root.stateRef.selectedObject.posX_ratio = Number(newRatioX.toFixed(4))
            root.stateRef.selectedObject.posY_ratio = Number(newRatioY.toFixed(4))
        }
        root.stateRef.posX_ratio = Number(newRatioX.toFixed(4))
        root.stateRef.posY_ratio = Number(newRatioY.toFixed(4))
        root.stateRef.posX = Math.round(newRatioX * targetSW)
        root.stateRef.posY = Math.round(newRatioY * targetSH)
    }

    component EdgeHandle: Rectangle {
        id: edgeHandleItem
        property string edge: "top" // "top", "bottom", "left", "right"
        readonly property bool isHorizontal: edge === "left" || edge === "right"
        readonly property real sign: (edge === "bottom" || edge === "right") ? 1.0 : -1.0

        z: 15
        visible: isHorizontal
            ? ((parent.height * root.zoomLevel) >= 52 && (parent.width * root.zoomLevel) >= 24)
            : ((parent.width * root.zoomLevel) >= 52 && (parent.height * root.zoomLevel) >= 24)
        x: {
            if (edge === "top" || edge === "bottom") return Math.round(parent.width / 2 - 14)
            if (edge === "left") return -5
            return parent.width - 5
        }
        y: {
            if (edge === "left" || edge === "right") return Math.round(parent.height / 2 - 14)
            if (edge === "top") return -5
            return parent.height - 5
        }
        width: isHorizontal ? 10 : 28
        height: isHorizontal ? 28 : 10
        radius: 3
        scale: root.gizmoScale
        transformOrigin: Item.Center
        color: edgeMa.pressed ? Theme.accent : Theme.surface
        border.color: Theme.accent
        border.width: 1

        property alias edgeMa: edgeMa

        MouseArea {
            id: edgeMa
            anchors.fill: parent
            anchors.margins: -2
            cursorShape: edgeHandleItem.isHorizontal ? Qt.SizeHorCursor : Qt.SizeVerCursor
            preventStealing: true

            property real startX: 0
            property real startY: 0
            property real origScale: 1.0
            property real startDim: 0
            property real origPosXRatio: 0.5
            property real origPosYRatio: 0.5
            property real origGroupOffX: 0
            property real origGroupOffY: 0

            function handlePress(mx, my, isShift, isCtrl) {
                var gp = root.mapToCanvas(edgeMa, mx, my)
                startX = gp.x
                startY = gp.y
                origScale = edgeHandleItem.isHorizontal ? root.stateRef.scaleX : root.stateRef.scaleY
                startDim = edgeHandleItem.isHorizontal ? root.curW : root.curH
                origPosXRatio = root.stateRef.posX_ratio ?? 0.5
                origPosYRatio = root.stateRef.posY_ratio ?? 0.5
                origGroupOffX = root.stateRef.groupOffsetX ?? 0
                origGroupOffY = root.stateRef.groupOffsetY ?? 0
                root.stateRef.beginTransaction(I18n.t("lockscreen.editor.actions.resize", "Resize"))
                root.stateRef.isInteracting = true
                root.stateRef.activeInteractionType = "stretch"
            }

            function handleMove(mx, my, isShift, isCtrl) {
                var gp = root.mapToCanvas(edgeMa, mx, my)
                var dx = gp.x - startX
                var dy = gp.y - startY
                var rotRad = (root.rotation ?? 0.0) * (Math.PI / 180.0)
                var localDelta = edgeHandleItem.isHorizontal
                    ? (dx * Math.cos(rotRad) + dy * Math.sin(rotRad))
                    : (-dx * Math.sin(rotRad) + dy * Math.cos(rotRad))
                var rawDeltaPx = localDelta * edgeHandleItem.sign

                var unitPx = edgeHandleItem.isHorizontal
                    ? (root.effBaseW * (root.isGroupChild ? root.effGroupScaleX : 1.0) * (root.stateRef.uniformScale ?? 1.0) * root.pScale * root.effMonitorScale)
                    : (root.effBaseH * (root.isGroupChild ? root.effGroupScaleY : 1.0) * (root.stateRef.uniformScale ?? 1.0) * root.pScale * root.effMonitorScale)
                if (unitPx <= 0.0001) unitPx = 1.0

                var effectiveShift = !!(isShift || (root.stateRef && root.stateRef.shiftPressed))
                var effectiveCtrl = !!(isCtrl || (root.stateRef && root.stateRef.ctrlPressed))

                if (root.isMediaTrackInfo) {
                    var unitBase = (root.isGroupChild ? (edgeHandleItem.isHorizontal ? root.effGroupScaleX : root.effGroupScaleY) : 1.0)
                        * (root.stateRef.uniformScale ?? 1.0) * root.pScale * root.effMonitorScale
                        * (edgeHandleItem.isHorizontal ? (root.stateRef.scaleX ?? 1.0) : (root.stateRef.scaleY ?? 1.0))
                    if (unitBase <= 0.0001) unitBase = 1.0

                    var minDim = edgeHandleItem.isHorizontal ? 20 : 14
                    var targetDim = effectiveShift
                        ? Math.max(minDim, Math.round(startDim + Math.round(rawDeltaPx)))
                        : Math.max(minDim, startDim + rawDeltaPx)
                    var deltaDim = targetDim - startDim
                    var newBaseDim = Math.max(minDim, Math.round(targetDim / unitBase))

                    if (edgeHandleItem.isHorizontal) {
                        root.stateRef.baseWidth = newBaseDim
                        root.stateRef.activeContentWidth = newBaseDim
                    } else {
                        root.stateRef.baseHeight = newBaseDim
                        root.stateRef.activeContentHeight = newBaseDim
                    }

                    if (effectiveCtrl) {
                        root.restoreEdgeCenterPosition(origPosXRatio, origPosYRatio, origGroupOffX, origGroupOffY)
                    } else {
                        var localShiftX = edgeHandleItem.isHorizontal ? (edgeHandleItem.sign * deltaDim / 2.0) : 0.0
                        var localShiftY = edgeHandleItem.isHorizontal ? 0.0 : (edgeHandleItem.sign * deltaDim / 2.0)
                        root.applyEdgeCenterShift(origPosXRatio, origPosYRatio, origGroupOffX, origGroupOffY, localShiftX, localShiftY, rotRad)
                    }
                    return
                }

                if (effectiveCtrl) {
                    // Modo anterior: simétrico desde el centro (manteniendo Ctrl)
                    root.restoreEdgeCenterPosition(origPosXRatio, origPosYRatio, origGroupOffX, origGroupOffY)
                    if (effectiveShift) {
                        var deltaPx = Math.round(rawDeltaPx)
                        var targetDim = Math.max(2, Math.round(startDim + deltaPx))
                        var newScale = Math.max(0.001, Math.min(100.0, targetDim / unitPx))
                        if (edgeHandleItem.isHorizontal) root.stateRef.scaleX = Number(newScale.toFixed(4))
                        else root.stateRef.scaleY = Number(newScale.toFixed(4))
                    } else {
                        var denom = unitPx / 2.0
                        var deltaFactor = rawDeltaPx / denom
                        var newScale = Math.max(0.02, Math.min(100.0, origScale + deltaFactor))
                        if (edgeHandleItem.isHorizontal) root.stateRef.scaleX = Number(newScale.toFixed(3))
                        else root.stateRef.scaleY = Number(newScale.toFixed(3))
                    }
                } else {
                    // Modo por defecto Figma: anclaje de borde opuesto
                    var targetDim = effectiveShift
                        ? Math.max(2, Math.round(startDim + Math.round(rawDeltaPx)))
                        : Math.max(2, startDim + rawDeltaPx)
                    var deltaDim = targetDim - startDim
                    var newScale = Math.max(0.001, Math.min(100.0, targetDim / unitPx))
                    if (edgeHandleItem.isHorizontal) root.stateRef.scaleX = Number(newScale.toFixed(effectiveShift ? 4 : 3))
                    else root.stateRef.scaleY = Number(newScale.toFixed(effectiveShift ? 4 : 3))

                    var localShiftX = edgeHandleItem.isHorizontal ? (edgeHandleItem.sign * deltaDim / 2.0) : 0.0
                    var localShiftY = edgeHandleItem.isHorizontal ? 0.0 : (edgeHandleItem.sign * deltaDim / 2.0)
                    root.applyEdgeCenterShift(origPosXRatio, origPosYRatio, origGroupOffX, origGroupOffY, localShiftX, localShiftY, rotRad)
                }
            }

            function handleRelease() {
                root.stateRef.isInteracting = false
                root.stateRef.activeInteractionType = ""
                if (root.isGroupChild && root.parentGroup) {
                    root.stateRef.recalculateGroupBounds(root.parentGroup.id)
                }
                root.stateRef.commitObjectsNow()
                root.stateRef.endTransaction()
            }

            onPressed: mouse => handlePress(mouse.x, mouse.y,
                !!((mouse.modifiers & Qt.ShiftModifier) || (root.stateRef && root.stateRef.shiftPressed)),
                !!((mouse.modifiers & Qt.ControlModifier) || (root.stateRef && root.stateRef.ctrlPressed)))
            onPositionChanged: mouse => {
                if (pressed) handleMove(mouse.x, mouse.y,
                    !!((mouse.modifiers & Qt.ShiftModifier) || (root.stateRef && root.stateRef.shiftPressed)),
                    !!((mouse.modifiers & Qt.ControlModifier) || (root.stateRef && root.stateRef.ctrlPressed)))
            }
            onReleased: handleRelease()
            onCanceled: {
                root.stateRef.isInteracting = false
                root.stateRef.activeInteractionType = ""
                root.stateRef.cancelTransaction()
            }
        }
    }

    // Tiradores laterales instanciados
    EdgeHandle { id: topEdgeHandle; edge: "top" }
    EdgeHandle { id: bottomEdgeHandle; edge: "bottom" }
    EdgeHandle { id: leftEdgeHandle; edge: "left" }
    EdgeHandle { id: rightEdgeHandle; edge: "right" }


    // 3. tiradores de esquina (redimensionado / escala figma con / sin shift)
    component CornerHandle: Rectangle {
        id: handle
        z: 16
        width: 12
        height: 12
        radius: 3
        scale: (handleMa.pressed ? 1.25 : 1.0) * root.gizmoScale
        transformOrigin: Item.Center
        color: handleMa.pressed ? Theme.accent : Theme.surface
        border.color: Theme.accent
        border.width: 1.5

        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 100; easing.type: Easing.OutCubic }
        }

        property int cornerIdx: 0 // 0=TL, 1=TR, 2=BR, 3=BL
        property alias handleMa: handleMa

        function handlePress(mx, my, isShift) {
            handleMa.handlePress(mx, my, isShift)
        }
        function handleMove(mx, my, isShift) {
            handleMa.handleMove(mx, my, isShift)
        }
        function handleRelease() {
            handleMa.handleRelease()
        }

        MouseArea {
            id: handleMa
            anchors.fill: parent
            anchors.margins: (Math.min(root.width, root.height) * root.zoomLevel) < 40 ? 0 : -5
            cursorShape: (cornerIdx === 0 || cornerIdx === 2) ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor
            preventStealing: true

            property real startX: 0
            property real startY: 0
            property real origScaleX: 1.0
            property real origScaleY: 1.0
            property real origUniformScale: 1.0
            property real startCurW: 100.0
            property real startCurH: 100.0

            function handlePress(mx, my, isShift) {
                var gp = root.mapToCanvas(handleMa, mx, my)
                startX = gp.x
                startY = gp.y
                origScaleX = root.stateRef.scaleX
                origScaleY = root.stateRef.scaleY
                origUniformScale = root.stateRef.uniformScale
                startCurW = Math.max(2.0, root.curW)
                startCurH = Math.max(2.0, root.curH)
                root.stateRef.beginTransaction(I18n.t("lockscreen.editor.actions.scale", "Scale element"))
                root.stateRef.isInteracting = true
                root.stateRef.activeInteractionType = "scale"
            }

            function handleMove(mx, my, isShift) {
                var gp = root.mapToCanvas(handleMa, mx, my)
                var dx = gp.x - startX
                var dy = gp.y - startY
                var rotRad = (root.rotation ?? 0.0) * (Math.PI / 180.0)
                var localDeltaX = dx * Math.cos(rotRad) + dy * Math.sin(rotRad)
                var localDeltaY = -dx * Math.sin(rotRad) + dy * Math.cos(rotRad)

                var dirX = (cornerIdx === 1 || cornerIdx === 2) ? 1.0 : -1.0
                var dirY = (cornerIdx === 2 || cornerIdx === 3) ? 1.0 : -1.0

                var deltaW = localDeltaX * dirX
                var deltaH = localDeltaY * dirY

                var denomW = startCurW / 2.0
                var denomH = startCurH / 2.0

                var rx = deltaW / (denomW > 0 ? denomW : 1.0)
                var ry = deltaH / (denomH > 0 ? denomH : 1.0)

                if (root.isMediaTrackInfo) {
                    var unitBaseX = ((root.isGroupChild ? root.effGroupScaleX : 1.0) * (root.stateRef.uniformScale ?? 1.0) * root.pScale * root.effMonitorScale * (root.stateRef.scaleX ?? 1.0))
                    var unitBaseY = ((root.isGroupChild ? root.effGroupScaleY : 1.0) * (root.stateRef.uniformScale ?? 1.0) * root.pScale * root.effMonitorScale * (root.stateRef.scaleY ?? 1.0))
                    if (unitBaseX <= 0.0001) unitBaseX = 1.0
                    if (unitBaseY <= 0.0001) unitBaseY = 1.0

                    var targetW = Math.max(20, startCurW + deltaW * 2)
                    var targetH = Math.max(14, startCurH + deltaH * 2)
                    if (isShift) {
                        var r = (startCurW > 0 && startCurH > 0) ? (startCurW / startCurH) : 1.0
                        if (Math.abs(deltaW) >= Math.abs(deltaH)) {
                            targetH = targetW / r
                        } else {
                            targetW = targetH * r
                        }
                    }
                    root.stateRef.baseWidth = Math.max(20, Math.round(targetW / unitBaseX))
                    root.stateRef.baseHeight = Math.max(14, Math.round(targetH / unitBaseY))
                    root.stateRef.activeContentWidth = root.stateRef.baseWidth
                    root.stateRef.activeContentHeight = root.stateRef.baseHeight
                    return
                }

                if (isShift) {
                    // Modo Proporcional Figma: bloquea relación de aspecto (ej. cuadrado perfecto)
                    var dominant = (Math.abs(rx) >= Math.abs(ry)) ? rx : ry
                    var factor = Math.max(0.02, 1.0 + dominant)
                    var newUniform = Math.max(0.02, Math.min(100.0, origUniformScale * factor))
                    root.stateRef.uniformScale = Number(newUniform.toFixed(3))
                    root.stateRef.scaleX = origScaleX
                    root.stateRef.scaleY = origScaleY
                } else {
                    // Modo Libre Figma: deforma libremente ancho y alto
                    var factorX = Math.max(0.02, 1.0 + rx)
                    var factorY = Math.max(0.02, 1.0 + ry)
                    var newScaleX = Math.max(0.02, Math.min(100.0, origScaleX * factorX))
                    var newScaleY = Math.max(0.02, Math.min(100.0, origScaleY * factorY))
                    root.stateRef.scaleX = Number(newScaleX.toFixed(3))
                    root.stateRef.scaleY = Number(newScaleY.toFixed(3))
                    root.stateRef.uniformScale = origUniformScale
                }
            }

            function handleRelease() {
                root.stateRef.isInteracting = false
                root.stateRef.activeInteractionType = ""
                if (root.isGroupChild && root.parentGroup) {
                    root.stateRef.recalculateGroupBounds(root.parentGroup.id)
                }
                root.stateRef.commitObjectsNow()
                root.stateRef.endTransaction()
            }

            onPressed: mouse => handlePress(mouse.x, mouse.y, !!((mouse.modifiers & Qt.ShiftModifier) || (root.stateRef && root.stateRef.shiftPressed)))
            onPositionChanged: mouse => { if (pressed) handleMove(mouse.x, mouse.y, !!((mouse.modifiers & Qt.ShiftModifier) || (root.stateRef && root.stateRef.shiftPressed))) }
            onReleased: handleRelease()
            onCanceled: {
                root.stateRef.isInteracting = false
                root.stateRef.activeInteractionType = ""
                root.stateRef.cancelTransaction()
            }
        }
    }

    // Top-Left
    CornerHandle { id: tlCornerHandle; x: -6; y: -6; cornerIdx: 0 }
    // Top-Right
    CornerHandle { id: trCornerHandle; x: parent.width - 6; y: -6; cornerIdx: 1 }
    // Bottom-Right
    CornerHandle { id: brCornerHandle; x: parent.width - 6; y: parent.height - 6; cornerIdx: 2 }
    // Bottom-Left
    CornerHandle { id: blCornerHandle; x: -6; y: parent.height - 6; cornerIdx: 3 }

    // 3.b. tiradores interactivos de parámetros geométricos (estilo figma)
    readonly property bool isCircleShape: root.stateRef.selectedObject && root.stateRef.selectedObject.type === "shape" && (root.stateRef.shapeType === "circle" || root.stateRef.selectedObject.shapeType === "circle")
    readonly property bool isPolygonShape: root.stateRef.selectedObject && root.stateRef.selectedObject.type === "shape" && (root.stateRef.shapeType === "triangle" || root.stateRef.shapeType === "polygon" || root.stateRef.selectedObject.shapeType === "triangle" || root.stateRef.selectedObject.shapeType === "polygon")
    readonly property bool isStarShape: root.stateRef.selectedObject && root.stateRef.selectedObject.type === "shape" && (root.stateRef.shapeType === "star" || root.stateRef.selectedObject.shapeType === "star")
    readonly property bool isRectShape: root.stateRef.selectedObject && (root.stateRef.selectedObject.type === "shape" || root.stateRef.selectedObject.type === "media_art") && !root.isCircleShape && !root.isPolygonShape && !root.isStarShape

    ShapeParamHandles {
        z: 14
        gizmoRoot: root
        stateRef: root.stateRef
    }

    // 4. mango de rotación ("lollipop handle")
    Item {
        id: rotAssembly
        x: Math.round(parent.width / 2)
        y: 0
        scale: root.gizmoScale
        transformOrigin: Item.Top
        z: 20

        // Tallo vertical
        Rectangle {
            x: -0.5
            y: -30
            width: 1
            height: 25
            color: Theme.accent
        }

        // Círculo de rotación
        Rectangle {
            id: rotHandle
            x: -7
            y: -44
            width: 14
            height: 14
            radius: 7
            color: rotMa.pressed ? Theme.accent : Theme.surface
            border.color: Theme.accent
            border.width: 2

            MouseArea {
                id: rotMa
                anchors.fill: parent
                anchors.margins: -8
                cursorShape: Qt.PointingHandCursor
                preventStealing: true

                property real startAngle: 0
                property real startObjRot: 0

                onPressed: mouse => {
                    var pivotGlobal = root.mapToItem(null, root.width * root.currentPivotX, root.height * root.currentPivotY)
                    var gp = mapToItem(null, mouse.x, mouse.y)
                    startAngle = Math.atan2(gp.y - pivotGlobal.y, gp.x - pivotGlobal.x) * (180.0 / Math.PI)
                    startObjRot = root.stateRef.rotation ?? 0.0
                    root.stateRef.beginTransaction(I18n.t("lockscreen.editor.actions.rotate", "Rotate element"))
                    root.stateRef.isInteracting = true
                    root.stateRef.activeInteractionType = "rotate"
                }

                onPositionChanged: mouse => {
                    if (pressed) {
                        var pivotGlobal = root.mapToItem(null, root.width * root.currentPivotX, root.height * root.currentPivotY)
                        var gp = mapToItem(null, mouse.x, mouse.y)
                        var curAngle = Math.atan2(gp.y - pivotGlobal.y, gp.x - pivotGlobal.x) * (180.0 / Math.PI)
                        var delta = curAngle - startAngle
                        while (delta > 180) delta -= 360
                        while (delta < -180) delta += 360
                        var deg = startObjRot + delta

                        if (root.isGroupChild && root.parentGroup) {
                            deg -= root.parentGroupRotation
                        }

                        // Normalizar a [-180, 180]
                        while (deg > 180) deg -= 360
                        while (deg < -180) deg += 360

                        // Snapping angular a múltiplos de 15° al presionar Shift
                        if ((mouse.modifiers & Qt.ShiftModifier) || (root.stateRef && root.stateRef.shiftPressed)) {
                            deg = Math.round(deg / 15.0) * 15.0
                        }

                        root.stateRef.rotation = Number(deg.toFixed(1))
                    }
                }

                onReleased: {
                    root.stateRef.isInteracting = false
                    root.stateRef.activeInteractionType = ""
                    if (root.isGroupChild && root.parentGroup) {
                        root.stateRef.recalculateGroupBounds(root.parentGroup.id)
                    }
                    root.stateRef.commitObjectsNow()
                    root.stateRef.endTransaction()
                }
                onCanceled: {
                    root.stateRef.isInteracting = false
                    root.stateRef.activeInteractionType = ""
                    root.stateRef.cancelTransaction()
                }
            }
        }
    }

    // 4.5. TIRADOR DE PIVOTE INTERACTIVO (Punto de Anclaje con Snapping)
    Item {
        id: pivotHandleAssembly
        readonly property bool pivotInteractive: ((Math.min(root.width, root.height) * root.zoomLevel) >= 64) || !!(root.stateRef && root.stateRef.altPressed)
        visible: !root.hasMultiSelection && root.stateRef && root.stateRef.selectedObjectId && !root.isGroupSelected
        x: root.width * root.currentPivotX
        y: root.height * root.currentPivotY
        z: 35

        Rectangle {
            id: pivotDot
            anchors.centerIn: parent
            width: 14
            height: 14
            radius: 7
            opacity: pivotMa.enabled ? 1.0 : 0.35
            color: pivotMa.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4) : (pivotHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : "transparent")
            border.color: Theme.accent
            border.width: 1.5
            scale: (pivotMa.pressed ? 1.4 : (pivotHov.hovered ? 1.2 : 1.0)) * root.gizmoScale
            transformOrigin: Item.Center

            Behavior on scale {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 90; easing.type: Easing.OutBack }
            }

            // Cruz central
            Rectangle {
                anchors.centerIn: parent
                width: 10
                height: 1
                color: Theme.accent
            }
            Rectangle {
                anchors.centerIn: parent
                width: 1
                height: 10
                color: Theme.accent
            }
            // Punto central sólido
            Rectangle {
                anchors.centerIn: parent
                width: 4
                height: 4
                radius: 2
                color: Theme.accent
            }

            HoverHandler { id: pivotHov }

            MouseArea {
                id: pivotMa
                anchors.fill: parent
                anchors.margins: -2
                enabled: pivotHandleAssembly.pivotInteractive
                cursorShape: Qt.PointingHandCursor
                preventStealing: true

                onPressed: mouse => {
                    root.stateRef.beginTransaction(I18n.t("lockscreen.editor.actions.edit_pivot", "Adjust Pivot Point"))
                    root.stateRef.isInteracting = true
                    root.stateRef.activeInteractionType = "pivot"
                }

                onPositionChanged: mouse => {
                    if (pressed) {
                        var lp = root.mapFromItem(pivotMa, mouse.x, mouse.y)
                        var rw = Math.max(1, root.width)
                        var rh = Math.max(1, root.height)
                        var rawPx = lp.x / rw
                        var rawPy = lp.y / rh

                        // Snapping a 0.0, 0.5, 1.0 con umbral de 10px escalado
                        var threshPx = 10.0 * root.gizmoScale
                        var threshX = threshPx / rw
                        var threshY = threshPx / rh

                        var snapTargets = [0.0, 0.5, 1.0]
                        var finalPx = rawPx
                        for (var sx = 0; sx < snapTargets.length; sx++) {
                            if (Math.abs(rawPx - snapTargets[sx]) <= threshX) {
                                finalPx = snapTargets[sx]
                                break
                            }
                        }

                        var finalPy = rawPy
                        for (var sy = 0; sy < snapTargets.length; sy++) {
                            if (Math.abs(rawPy - snapTargets[sy]) <= threshY) {
                                finalPy = snapTargets[sy]
                                break
                            }
                        }

                        finalPx = Number(finalPx.toFixed(4))
                        finalPy = Number(finalPy.toFixed(4))

                        root.stateRef.setPivotKeepVisualPosition(finalPx, finalPy)
                    }
                }

                onReleased: {
                    root.stateRef.isInteracting = false
                    root.stateRef.activeInteractionType = ""
                    root.stateRef.commitObjectsNow()
                    root.stateRef.endTransaction()
                    root.stateRef.commitAction("Ajustar Pivote")
                }

                onCanceled: {
                    root.stateRef.isInteracting = false
                    root.stateRef.activeInteractionType = ""
                    root.stateRef.cancelTransaction()
                }
            }
        }
    }

    // 4.6. OVERLAY INTERACTIVO DE DEGRADADO ESTILO FIGMA (P0, P1, P2 y Stops)
    GradientGizmoOverlay {
        id: gradientGizmoOverlay
        anchors.fill: parent
        stateRef: root.stateRef
        gizmoScale: root.gizmoScale
    }

    GizmoHudPill {
        stateRef: root.stateRef
        curW: root.curW
        curH: root.curH
        gizmoScale: root.gizmoScale
        hasDynamicPosExpr: Boolean(root.liveWidget && root.liveWidget.hasDynamicPosExpr)
    }
}
