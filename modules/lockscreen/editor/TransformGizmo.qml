import QtQuick
import Quickshell
import quickshell 1.0
import ".."

Item {
    id: root

    required property var stateRef
    property real screenWidth: parent.width > 0 ? parent.width : 1920
    property real screenHeight: parent.height > 0 ? parent.height : 1080
    property real monitorScaleFactor: 1.0
    property var screen: null
    property string screenName: ""
    property bool isPrimaryScreen: false
    readonly property bool isDragging: dragBody.pressed
    property Item canvasContainer: null
    function mapToCanvas(srcItem, mx, my) {
        return srcItem.mapToItem(canvasContainer ? canvasContainer : null, mx, my)
    }

    readonly property real zoomLevel: (root.stateRef && root.stateRef.canvasZoom > 0.001) ? root.stateRef.canvasZoom : 1.0
    // Factor de escala inverso para que los controles visuales del gizmo mantengan su tamaño constante e intuitivo en pantalla
    readonly property real gizmoScale: Math.max(0.15, Math.min(1.25, 1.0 / zoomLevel))

    property alias topEdgeMa: topEdgeMa
    property alias bottomEdgeMa: bottomEdgeMa
    property alias leftEdgeMa: leftEdgeMa
    property alias rightEdgeMa: rightEdgeMa
    property alias tlCornerHandle: tlCornerHandle
    property alias trCornerHandle: trCornerHandle
    property alias brCornerHandle: brCornerHandle
    property alias blCornerHandle: blCornerHandle

    readonly property bool isWallpaperMaskSelected: !hasMultiSelection && !!(stateRef && stateRef.selectedObject && stateRef.selectedObject.type === "wallpaper_mask")
    readonly property bool isMediaTrackInfo: !hasMultiSelection && !!(stateRef && stateRef.selectedObject && (stateRef.selectedObject.type === "media_title" || stateRef.selectedObject.type === "media_artist" || stateRef.selectedObject.type === "media_position" || stateRef.selectedObject.type === "media_duration"))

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

    enabled: !root.isWallpaperMaskSelected && (root.isObjectVisibleHere || root.isDragging) && !(root.stateRef && root.stateRef.spacePressed)
    visible: !root.isWallpaperMaskSelected && root.stateRef && root.stateRef.hudVisible && root.stateRef.selectedObject !== null && (root.stateRef.objects ? root.stateRef.objects.length > 0 : false) && (root.isObjectVisibleHere || root.isDragging)
    opacity: (visible && root.isObjectVisibleHere && !root.isWallpaperMaskSelected) ? 1.0 : 0.0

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
        if (!grp) return { x: Math.round(targetScreenWidth * 0.5), y: Math.round(targetScreenHeight * 0.5), rot: 0.0, scaleX: 1.0, scaleY: 1.0 }
        var isGrpSel = root.stateRef && root.stateRef.selectedObjectId === grp.id
        if (grp.groupId && root.stateRef) {
            var p = root.stateRef.getObjectById(grp.groupId)
            if (p) {
                var pPos = getGroupWorldPos(p)
                var offX = (isGrpSel ? root.stateRef.groupOffsetX : (grp.groupOffsetX ?? 0)) * pPos.scaleX
                var offY = (isGrpSel ? root.stateRef.groupOffsetY : (grp.groupOffsetY ?? 0)) * pPos.scaleY
                var rad = pPos.rot * (Math.PI / 180.0)
                var wx = pPos.x + Math.round(offX * Math.cos(rad) - offY * Math.sin(rad))
                var wy = pPos.y + Math.round(offX * Math.sin(rad) + offY * Math.cos(rad))
                var myRot = pPos.rot + (isGrpSel ? (root.stateRef.rotation ?? 0.0) : (grp.rotation ?? 0.0))
                var mySx = pPos.scaleX * ((isGrpSel ? (root.stateRef.scaleX ?? 1.0) : (grp.scaleX ?? 1.0)) * (isGrpSel ? (root.stateRef.uniformScale ?? 1.0) : (grp.uniformScale ?? 1.0)))
                var mySy = pPos.scaleY * ((isGrpSel ? (root.stateRef.scaleY ?? 1.0) : (grp.scaleY ?? 1.0)) * (isGrpSel ? (root.stateRef.uniformScale ?? 1.0) : (grp.uniformScale ?? 1.0)))
                return { x: wx, y: wy, rot: myRot, scaleX: mySx, scaleY: mySy }
            }
        }
        var rx = isGrpSel ? root.stateRef.posX_ratio : (grp.posX_ratio ?? 0.5)
        var ry = isGrpSel ? root.stateRef.posY_ratio : (grp.posY_ratio ?? 0.5)
        var rot = isGrpSel ? (root.stateRef.rotation ?? 0.0) : (grp.rotation ?? 0.0)
        var sx = (isGrpSel ? (root.stateRef.scaleX ?? 1.0) : (grp.scaleX ?? 1.0)) * (isGrpSel ? (root.stateRef.uniformScale ?? 1.0) : (grp.uniformScale ?? 1.0))
        var sy = (isGrpSel ? (root.stateRef.scaleY ?? 1.0) : (grp.scaleY ?? 1.0)) * (isGrpSel ? (root.stateRef.uniformScale ?? 1.0) : (grp.uniformScale ?? 1.0))
        return { x: Math.round(rx * targetScreenWidth), y: Math.round(ry * targetScreenHeight), rot: rot, scaleX: sx, scaleY: sy }
    }

    readonly property var parentGroupWorldPos: getGroupWorldPos(parentGroup)

    // Bloqueo de posición (heredado si algún grupo ancestro está bloqueado)
    readonly property bool isCurrentLocked: {
        if (!root.stateRef || !root.stateRef.selectedObject) return false
        if (root.stateRef.selectedObject.locked) return true
        var cur = parentGroup
        while (cur) {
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
        while (cur) {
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

    function getScreenScale(sc) {
        if (!sc) return root.monitorScaleFactor
        var sH = (sc.height > 0) ? sc.height : 1080
        var baseFactor = sH / 1080.0
        var sName = sc.name || ""
        if (sName && typeof HyprlandEvents !== "undefined") {
            var hMon = HyprlandEvents.getMonitor(sName)
            if (hMon && hMon.scale && hMon.scale > 0 && Math.abs(hMon.scale - 1.0) > 0.01) {
                return baseFactor * hMon.scale
            }
        }
        return baseFactor
    }

    readonly property bool responsiveScale: {
        if (isGroupSelected) return stateRef.responsiveScale ?? false
        if (isGroupChild && parentGroup) return parentGroup.responsiveScale ?? false
        return stateRef ? (stateRef.responsiveScale ?? true) : true
    }
    readonly property real effMonitorScale: (isGroupSelected || isGroupChild)
        ? (responsiveScale ? getScreenScale(objectScreen) : 1.0)
        : (responsiveScale ? getScreenScale(objectScreen) : 1.0)

    // Resolución de la pantalla asignada al objeto para posicionamiento relativo en lienzo multi-pantalla
    readonly property var objectScreen: {
        if (!stateRef || !stateRef.selectedObject) return root.screen
        var ts = stateRef.selectedObject.targetScreen ?? "all"
        if (ts === "all") {
            return (stateRef.activeScreen) ? stateRef.activeScreen : root.screen
        }
        if (ts === "primary") return (Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0] : root.screen
        if (ts === "secondary") return (Quickshell.screens && Quickshell.screens.length > 1) ? Quickshell.screens[1] : root.screen
        var screens = Quickshell.screens ?? []
        for (var i = 0; i < screens.length; i++) {
            if (screens[i] && screens[i].name === ts) return screens[i]
        }
        return root.screen
    }

    readonly property real screenRelOffsetX: (objectScreen && root.screen && objectScreen !== root.screen) ? (objectScreen.x - root.screen.x) : 0
    readonly property real screenRelOffsetY: (objectScreen && root.screen && objectScreen !== root.screen) ? (objectScreen.y - root.screen.y) : 0
    readonly property real targetScreenWidth: (objectScreen && objectScreen.width > 0) ? objectScreen.width : root.screenWidth
    readonly property real targetScreenHeight: (objectScreen && objectScreen.height > 0) ? objectScreen.height : root.screenHeight

    readonly property real localBasePosX: {
        if (!stateRef) return screenRelOffsetX + Math.round(targetScreenWidth / 2)
        if (isGroupChild && parentGroup) {
            var grpX = parentGroupWorldPos.x
            var unrotX = (stateRef.groupOffsetX ?? 0) * effGroupScaleX
            var unrotY = (stateRef.groupOffsetY ?? 0) * effGroupScaleY
            var rad = parentGroupRotation * (Math.PI / 180.0)
            var rotX = unrotX * Math.cos(rad) - unrotY * Math.sin(rad)
            return screenRelOffsetX + grpX + Math.round(rotX)
        }
        return screenRelOffsetX + Math.round((stateRef.posX_ratio ?? 0.5) * targetScreenWidth)
    }
    readonly property real localBasePosY: {
        if (!stateRef) return screenRelOffsetY + Math.round(targetScreenHeight / 2)
        if (isGroupChild && parentGroup) {
            var grpY = parentGroupWorldPos.y
            var unrotX = (stateRef.groupOffsetX ?? 0) * effGroupScaleX
            var unrotY = (stateRef.groupOffsetY ?? 0) * effGroupScaleY
            var rad = parentGroupRotation * (Math.PI / 180.0)
            var rotY = unrotX * Math.sin(rad) + unrotY * Math.cos(rad)
            return screenRelOffsetY + grpY + Math.round(rotY)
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
        var grpId = stateRef.selectedObject.id
        var count = 0
        var minL = 999999, maxR = -999999, minT = 999999, maxB = -999999
        var minUnscaledL = 999999, maxUnscaledR = -999999, minUnscaledT = 999999, maxUnscaledB = -999999

        var grpScaleX = (stateRef.scaleX ?? 1.0) * (stateRef.uniformScale ?? 1.0)
        var grpScaleY = (stateRef.scaleY ?? 1.0) * (stateRef.uniformScale ?? 1.0)

        for (var i = 0; i < stateRef.objects.length; i++) {
            var o = stateRef.objects[i]
            if (o.groupId === grpId) {
                var offX = o.groupOffsetX ?? 0
                var offY = o.groupOffsetY ?? 0
                var oScaleX = (o.scaleX ?? 1.0) * (o.uniformScale ?? 1.0)
                var oScaleY = (o.scaleY ?? 1.0) * (o.uniformScale ?? 1.0)
                var baseW = 0
                var baseH = 0
                if (o.type === "group") {
                    baseW = (o.groupWidth > 0 ? o.groupWidth : 100) * oScaleX
                    baseH = (o.groupHeight > 0 ? o.groupHeight : 100) * oScaleY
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
        : (isGroupChild
            ? Math.max(30, effBaseW * stateRef.scaleX * stateRef.uniformScale * effGroupScaleX * pScale * effMonitorScale)
            : Math.max(30, effBaseW * stateRef.scaleX * stateRef.uniformScale * pScale * effMonitorScale))

    readonly property real curH: (isGroupSelected && groupChildrenBounds)
        ? Math.max(30, groupChildrenBounds.scaledH * pScale * effMonitorScale)
        : (isGroupChild
            ? Math.max(30, effBaseH * stateRef.scaleY * stateRef.uniformScale * effGroupScaleY * pScale * effMonitorScale)
            : Math.max(30, effBaseH * stateRef.scaleY * stateRef.uniformScale * pScale * effMonitorScale))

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

            var ox = Math.round((o.posX_ratio ?? 0.5) * sW)
            var oy = Math.round((o.posY_ratio ?? 0.5) * sH)
            var ow = o.type === "group" ? (o.groupWidth || 200) : Math.max(30, (o.activeContentWidth > 0 ? o.activeContentWidth : (o.baseWidth || 320)) * (o.scaleX || 1.0) * (o.uniformScale || 1.0))
            var oh = o.type === "group" ? (o.groupHeight || 200) : Math.max(30, (o.activeContentHeight > 0 ? o.activeContentHeight : (o.baseHeight || 130)) * (o.scaleY || 1.0) * (o.uniformScale || 1.0))

            minL = Math.min(minL, ox - ow / 2)
            maxR = Math.max(maxR, ox + ow / 2)
            minT = Math.min(minT, oy - oh / 2)
            maxB = Math.max(maxB, oy + oh / 2)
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

    // Posición del contenedor (Top-Left del bounding box centrado en posX/posY con parallax o envolvente multi-selección/grupo)
    x: (hasMultiSelection && multiSelectionBounds)
        ? Math.round(multiSelectionBounds.x + effParallaxX)
        : (isGroupSelected && groupChildrenBounds)
            ? Math.round((localBasePosX + effParallaxX + groupRotCenterOffsetX) - curW / 2)
            : Math.round((localBasePosX + effParallaxX) - curW / 2)

    y: (hasMultiSelection && multiSelectionBounds)
        ? Math.round(multiSelectionBounds.y + effParallaxY)
        : (isGroupSelected && groupChildrenBounds)
            ? Math.round((localBasePosY + effParallaxY + groupRotCenterOffsetY) - curH / 2)
            : Math.round((localBasePosY + effParallaxY) - curH / 2)

    readonly property real gizmoPerspX: hasMultiSelection ? 0.0 : ((stateRef ? (stateRef.perspectiveX ?? 0.0) : 0.0) + (parentGroup ? parentGroupPerspX : 0.0))
    readonly property real gizmoPerspY: hasMultiSelection ? 0.0 : ((stateRef ? (stateRef.perspectiveY ?? 0.0) : 0.0) + (parentGroup ? parentGroupPerspY : 0.0))
    readonly property real gizmoPerspDist: parentGroup ? parentGroupPerspDist : (stateRef ? (stateRef.perspectiveDistance ?? 800.0) : 800.0)

    width: (hasMultiSelection && multiSelectionBounds) ? Math.max(30, multiSelectionBounds.w) : curW
    height: (hasMultiSelection && multiSelectionBounds) ? Math.max(30, multiSelectionBounds.h) : curH
    rotation: hasMultiSelection ? 0 : ((stateRef ? (stateRef.rotation ?? 0.0) : 0.0) + (parentGroup ? parentGroupRotation : 0.0))
    transformOrigin: Item.Center

    transform: PerspectiveTransform {
        originX: root.width / 2
        originY: root.height / 2
        perspX: root.gizmoPerspX
        perspY: root.gizmoPerspY
        focalDistance: root.gizmoPerspDist
    }

    // ─────────────────────────────────────────────────────────────────────────
    // UTILIDAD: Calcular bounds de un objeto
    // ─────────────────────────────────────────────────────────────────────────
    function _getObjectBounds(obj, sW, sH) {
        var cx = (obj.posX_ratio ?? 0.5) * sW
        var cy = (obj.posY_ratio ?? 0.5) * sH
        if (stateRef && obj.groupId) {
            var wc = stateRef.getObjectWorldCenter(obj)
            if (wc) {
                cx = wc.x
                cy = wc.y
            }
        }
        var w = obj.type === "group" ? (obj.groupWidth || 200) : Math.max(30, (obj.activeContentWidth > 0 ? obj.activeContentWidth : (obj.baseWidth || 320)) * (obj.scaleX || 1.0) * (obj.uniformScale || 1.0))
        var h = obj.type === "group" ? (obj.groupHeight || 200) : Math.max(30, (obj.activeContentHeight > 0 ? obj.activeContentHeight : (obj.baseHeight || 130)) * (obj.scaleY || 1.0) * (obj.uniformScale || 1.0))
        return { cx: cx, cy: cy, w: w, h: h, left: cx - w / 2, right: cx + w / 2, top: cy - h / 2, bottom: cy + h / 2 }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // LÓGICA DE SNAPPING MAGNÉTICO (v2 — Proximity-Weighted Candidates)
    // ─────────────────────────────────────────────────────────────────────────
    function checkSnapping(rawX, rawY, w, h) {
        var sW = w || root.screenWidth
        var sH = h || root.screenHeight

        if (!stateRef.snapEnabled) {
            stateRef.snappedCenterX = false
            stateRef.snappedCenterY = false
            stateRef.snappedThirdLeft = false
            stateRef.snappedThirdRight = false
            stateRef.snappedThirdTop = false
            stateRef.snappedThirdBottom = false
            stateRef.activeSmartGuides = []
            stateRef.dragSpacingInfo = []
            return { x: rawX, y: rawY }
        }

        var thresh = stateRef.snapThreshold
        var xCandidates = [] // { snapPos, delta, distance, guide, isCanvas, isParent }
        var yCandidates = []
        var diagMax = Math.sqrt(sW * sW + sH * sH) * 0.4

        // ── 1. Canvas Guides (Centro, Tercios) ──────────────────────────────
        var cX = sW / 2.0, cY = sH / 2.0
        var dCx = Math.abs(rawX - cX)
        if (dCx <= thresh)
            xCandidates.push({ snapPos: cX, delta: dCx, distance: 0, guide: { type: "v", pos: cX, min: 0, max: sH }, isCanvas: true, canvasId: "centerX" })
        var dCy = Math.abs(rawY - cY)
        if (dCy <= thresh)
            yCandidates.push({ snapPos: cY, delta: dCy, distance: 0, guide: { type: "h", pos: cY, min: 0, max: sW }, isCanvas: true, canvasId: "centerY" })

        var tX1 = sW / 3.0, tX2 = (sW * 2.0) / 3.0
        var tY1 = sH / 3.0, tY2 = (sH * 2.0) / 3.0
        var dTx1 = Math.abs(rawX - tX1)
        if (dTx1 <= thresh)
            xCandidates.push({ snapPos: tX1, delta: dTx1, distance: 0, guide: { type: "v", pos: tX1, min: 0, max: sH }, isCanvas: true, canvasId: "thirdLeft" })
        var dTx2 = Math.abs(rawX - tX2)
        if (dTx2 <= thresh)
            xCandidates.push({ snapPos: tX2, delta: dTx2, distance: 0, guide: { type: "v", pos: tX2, min: 0, max: sH }, isCanvas: true, canvasId: "thirdRight" })
        var dTy1 = Math.abs(rawY - tY1)
        if (dTy1 <= thresh)
            yCandidates.push({ snapPos: tY1, delta: dTy1, distance: 0, guide: { type: "h", pos: tY1, min: 0, max: sW }, isCanvas: true, canvasId: "thirdTop" })
        var dTy2 = Math.abs(rawY - tY2)
        if (dTy2 <= thresh)
            yCandidates.push({ snapPos: tY2, delta: dTy2, distance: 0, guide: { type: "h", pos: tY2, min: 0, max: sW }, isCanvas: true, canvasId: "thirdBottom" })

        // ── 2. Smart Guides contra otros objetos (proximity-weighted) ────────
        if (stateRef.objects && stateRef.selectedObjectId) {
            var myW = root.curW
            var myH = root.curH
            var myLeft = rawX - myW / 2, myRight = rawX + myW / 2
            var myTop = rawY - myH / 2, myBottom = rawY + myH / 2

            var selIds = stateRef.selectedObjectIds || [stateRef.selectedObjectId]

            // 2a. Parent group container snap
            if (stateRef.selectedObject && stateRef.selectedObject.groupId) {
                var parentGrp = stateRef.getObjectById(stateRef.selectedObject.groupId)
                if (parentGrp) {
                    var pb = _getObjectBounds(parentGrp, sW, sH)
                    // Centrado horizontal en el padre
                    var dpCx = Math.abs(rawX - pb.cx)
                    if (dpCx <= thresh)
                        xCandidates.push({ snapPos: pb.cx, delta: dpCx, distance: 0, guide: { type: "v", pos: pb.cx, min: pb.top, max: pb.bottom }, isParent: true })
                    // Centrado vertical en el padre
                    var dpCy = Math.abs(rawY - pb.cy)
                    if (dpCy <= thresh)
                        yCandidates.push({ snapPos: pb.cy, delta: dpCy, distance: 0, guide: { type: "h", pos: pb.cy, min: pb.left, max: pb.right }, isParent: true })
                    // Bordes del padre
                    var pEdgesX = [
                        { from: myLeft, to: pb.left, snap: pb.left + myW / 2 },
                        { from: myRight, to: pb.right, snap: pb.right - myW / 2 },
                    ]
                    for (var pxi = 0; pxi < pEdgesX.length; pxi++) {
                        var pxe = pEdgesX[pxi]
                        var pxd = Math.abs(pxe.from - pxe.to)
                        if (pxd <= thresh)
                            xCandidates.push({ snapPos: pxe.snap, delta: pxd, distance: 0, guide: { type: "v", pos: pxe.to, min: pb.top, max: pb.bottom }, isParent: true })
                    }
                    var pEdgesY = [
                        { from: myTop, to: pb.top, snap: pb.top + myH / 2 },
                        { from: myBottom, to: pb.bottom, snap: pb.bottom - myH / 2 },
                    ]
                    for (var pyi = 0; pyi < pEdgesY.length; pyi++) {
                        var pye = pEdgesY[pyi]
                        var pyd = Math.abs(pye.from - pye.to)
                        if (pyd <= thresh)
                            yCandidates.push({ snapPos: pye.snap, delta: pyd, distance: 0, guide: { type: "h", pos: pye.to, min: pb.left, max: pb.right }, isParent: true })
                    }
                }
            }

            // 2b. Object-to-object snapping
            for (var oi = 0; oi < stateRef.objects.length; oi++) {
                var other = stateRef.objects[oi]
                if (selIds.indexOf(other.id) !== -1) continue
                if (other.groupId && selIds.indexOf(other.groupId) !== -1) continue
                if (other.type === "wallpaper_mask") continue

                var ob = _getObjectBounds(other, sW, sH)
                var dist = Math.sqrt((rawX - ob.cx) * (rawX - ob.cx) + (rawY - ob.cy) * (rawY - ob.cy))

                // X alignment checks
                var xChecks = [
                    { from: rawX,    to: ob.cx,    snap: ob.cx,               gMin: Math.min(rawY, ob.cy), gMax: Math.max(rawY, ob.cy) },
                    { from: myLeft,  to: ob.left,  snap: ob.left + myW / 2,   gMin: Math.min(myTop, ob.top), gMax: Math.max(myBottom, ob.bottom) },
                    { from: myRight, to: ob.right, snap: ob.right - myW / 2,  gMin: Math.min(myTop, ob.top), gMax: Math.max(myBottom, ob.bottom) },
                    { from: myLeft,  to: ob.right, snap: ob.right + myW / 2,  gMin: Math.min(myTop, ob.top), gMax: Math.max(myBottom, ob.bottom) },
                    { from: myRight, to: ob.left,  snap: ob.left - myW / 2,   gMin: Math.min(myTop, ob.top), gMax: Math.max(myBottom, ob.bottom) },
                ]
                for (var xi = 0; xi < xChecks.length; xi++) {
                    var xck = xChecks[xi]
                    var xdelta = Math.abs(xck.from - xck.to)
                    if (xdelta <= thresh)
                        xCandidates.push({ snapPos: xck.snap, delta: xdelta, distance: dist, guide: { type: "v", pos: xck.to, min: xck.gMin, max: xck.gMax } })
                }

                // Y alignment checks
                var yChecks = [
                    { from: rawY,     to: ob.cy,     snap: ob.cy,                gMin: Math.min(rawX, ob.cx), gMax: Math.max(rawX, ob.cx) },
                    { from: myTop,    to: ob.top,    snap: ob.top + myH / 2,    gMin: Math.min(myLeft, ob.left), gMax: Math.max(myRight, ob.right) },
                    { from: myBottom, to: ob.bottom, snap: ob.bottom - myH / 2, gMin: Math.min(myLeft, ob.left), gMax: Math.max(myRight, ob.right) },
                    { from: myTop,    to: ob.bottom, snap: ob.bottom + myH / 2, gMin: Math.min(myLeft, ob.left), gMax: Math.max(myRight, ob.right) },
                    { from: myBottom, to: ob.top,    snap: ob.top - myH / 2,    gMin: Math.min(myLeft, ob.left), gMax: Math.max(myRight, ob.right) },
                ]
                for (var yi = 0; yi < yChecks.length; yi++) {
                    var yck = yChecks[yi]
                    var ydelta = Math.abs(yck.from - yck.to)
                    if (ydelta <= thresh)
                        yCandidates.push({ snapPos: yck.snap, delta: ydelta, distance: dist, guide: { type: "h", pos: yck.to, min: yck.gMin, max: yck.gMax } })
                }
            }

            // ── 3. Equal Spacing Detection ──────────────────────────────────
            // Find neighbors in the same horizontal/vertical lane and check for even distribution
            var horizNeighbors = []
            var vertNeighbors = []
            for (var ei = 0; ei < stateRef.objects.length; ei++) {
                var eobj = stateRef.objects[ei]
                if (selIds.indexOf(eobj.id) !== -1) continue
                if (eobj.type === "wallpaper_mask") continue
                var eb = _getObjectBounds(eobj, sW, sH)
                // Horizontal lane: overlapping Y range
                if (eb.bottom > myTop && eb.top < myBottom)
                    horizNeighbors.push(eb)
                // Vertical lane: overlapping X range
                if (eb.right > myLeft && eb.left < myRight)
                    vertNeighbors.push(eb)
            }

            // Horizontal equal spacing: find pairs where we sit between them
            horizNeighbors.sort(function(a, b) { return a.cx - b.cx })
            for (var hi = 0; hi < horizNeighbors.length - 1; hi++) {
                var hLeft = horizNeighbors[hi]
                var hRight = horizNeighbors[hi + 1]
                // Only if the object fits between the two
                if (hLeft.right < rawX && hRight.left > rawX) {
                    var evenX = (hLeft.right + hRight.left) / 2
                    var eqDelta = Math.abs(rawX - evenX)
                    if (eqDelta <= thresh * 1.5) {
                        var eqDist = Math.min(
                            Math.sqrt((rawX - hLeft.cx) * (rawX - hLeft.cx) + (rawY - hLeft.cy) * (rawY - hLeft.cy)),
                            Math.sqrt((rawX - hRight.cx) * (rawX - hRight.cx) + (rawY - hRight.cy) * (rawY - hRight.cy))
                        )
                        xCandidates.push({ snapPos: evenX, delta: eqDelta * 0.5, distance: eqDist, guide: { type: "v", pos: evenX, min: Math.min(myTop, hLeft.top, hRight.top), max: Math.max(myBottom, hLeft.bottom, hRight.bottom) }, isEqualSpacing: true })
                    }
                }
            }
            // Vertical equal spacing
            vertNeighbors.sort(function(a, b) { return a.cy - b.cy })
            for (var vi = 0; vi < vertNeighbors.length - 1; vi++) {
                var vTop = vertNeighbors[vi]
                var vBottom = vertNeighbors[vi + 1]
                if (vTop.bottom < rawY && vBottom.top > rawY) {
                    var evenY = (vTop.bottom + vBottom.top) / 2
                    var eqDeltaY = Math.abs(rawY - evenY)
                    if (eqDeltaY <= thresh * 1.5) {
                        var eqDistY = Math.min(
                            Math.sqrt((rawX - vTop.cx) * (rawX - vTop.cx) + (rawY - vTop.cy) * (rawY - vTop.cy)),
                            Math.sqrt((rawX - vBottom.cx) * (rawX - vBottom.cx) + (rawY - vBottom.cy) * (rawY - vBottom.cy))
                        )
                        yCandidates.push({ snapPos: evenY, delta: eqDeltaY * 0.5, distance: eqDistY, guide: { type: "h", pos: evenY, min: Math.min(myLeft, vTop.left, vBottom.left), max: Math.max(myRight, vTop.right, vBottom.right) }, isEqualSpacing: true })
                    }
                }
            }
        }

        // ── 4. Select BEST candidate per axis (proximity-weighted) ──────────
        function scoreCand(c) {
            var penalty = (c.distance > diagMax && !c.isCanvas && !c.isParent) ? (c.distance - diagMax) * 0.05 : 0
            return c.delta + penalty
        }
        xCandidates.sort(function(a, b) { var sa = scoreCand(a), sb = scoreCand(b); return sa !== sb ? sa - sb : a.distance - b.distance })
        yCandidates.sort(function(a, b) { var sa = scoreCand(a), sb = scoreCand(b); return sa !== sb ? sa - sb : a.distance - b.distance })

        var finalX = rawX, finalY = rawY
        var guides = []

        // Update canvas snap flags
        stateRef.snappedCenterX = false
        stateRef.snappedCenterY = false
        stateRef.snappedThirdLeft = false
        stateRef.snappedThirdRight = false
        stateRef.snappedThirdTop = false
        stateRef.snappedThirdBottom = false

        if (xCandidates.length > 0) {
            var bestX = xCandidates[0]
            finalX = bestX.snapPos
            guides.push(bestX.guide)
            if (bestX.isCanvas) {
                if (bestX.canvasId === "centerX") stateRef.snappedCenterX = true
                else if (bestX.canvasId === "thirdLeft") stateRef.snappedThirdLeft = true
                else if (bestX.canvasId === "thirdRight") stateRef.snappedThirdRight = true
            }
        }
        if (yCandidates.length > 0) {
            var bestY = yCandidates[0]
            finalY = bestY.snapPos
            guides.push(bestY.guide)
            if (bestY.isCanvas) {
                if (bestY.canvasId === "centerY") stateRef.snappedCenterY = true
                else if (bestY.canvasId === "thirdTop") stateRef.snappedThirdTop = true
                else if (bestY.canvasId === "thirdBottom") stateRef.snappedThirdBottom = true
            }
        }

        stateRef.activeSmartGuides = guides

        // ── 5. Compute drag spacing labels ──────────────────────────────────
        computeDragSpacing(finalX, finalY, root.curW, root.curH, selIds || [stateRef.selectedObjectId], sW, sH)

        return { x: finalX, y: finalY }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // SPACING LABELS: Calcular distancias a vecinos durante drag
    // ─────────────────────────────────────────────────────────────────────────
    function computeDragSpacing(cx, cy, myW, myH, selIds, sW, sH) {
        if (!stateRef.objects || !stateRef.snapEnabled) {
            stateRef.dragSpacingInfo = []
            return
        }
        var myL = cx - myW / 2, myR = cx + myW / 2
        var myT = cy - myH / 2, myB = cy + myH / 2
        var spacings = []
        var nearLeft = null, nearRight = null, nearTop = null, nearBottom = null

        for (var oi = 0; oi < stateRef.objects.length; oi++) {
            var other = stateRef.objects[oi]
            if (selIds.indexOf(other.id) !== -1) continue
            if (other.type === "wallpaper_mask") continue
            var ob = _getObjectBounds(other, sW, sH)

            // Horizontal neighbors (overlapping Y lane)
            if (ob.bottom > myT && ob.top < myB) {
                if (ob.right <= myL) {
                    var gapL = myL - ob.right
                    if (!nearLeft || gapL < nearLeft.gap)
                        nearLeft = { gap: gapL, edge: ob.right }
                }
                if (ob.left >= myR) {
                    var gapR = ob.left - myR
                    if (!nearRight || gapR < nearRight.gap)
                        nearRight = { gap: gapR, edge: ob.left }
                }
            }

            // Vertical neighbors (overlapping X lane)
            if (ob.right > myL && ob.left < myR) {
                if (ob.bottom <= myT) {
                    var gapT = myT - ob.bottom
                    if (!nearTop || gapT < nearTop.gap)
                        nearTop = { gap: gapT, edge: ob.bottom }
                }
                if (ob.top >= myB) {
                    var gapB = ob.top - myB
                    if (!nearBottom || gapB < nearBottom.gap)
                        nearBottom = { gap: gapB, edge: ob.top }
                }
            }
        }

        var maxGap = Math.max(sW, sH) * 0.5
        if (nearLeft && nearLeft.gap > 0 && nearLeft.gap < maxGap)
            spacings.push({ axis: "h", start: nearLeft.edge, length: nearLeft.gap, labelY: cy })
        if (nearRight && nearRight.gap > 0 && nearRight.gap < maxGap)
            spacings.push({ axis: "h", start: myR, length: nearRight.gap, labelY: cy })
        if (nearTop && nearTop.gap > 0 && nearTop.gap < maxGap)
            spacings.push({ axis: "v", start: nearTop.edge, length: nearTop.gap, labelX: cx })
        if (nearBottom && nearBottom.gap > 0 && nearBottom.gap < maxGap)
            spacings.push({ axis: "v", start: myB, length: nearBottom.gap, labelX: cx })

        stateRef.dragSpacingInfo = spacings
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

    // ─────────────────────────────────────────────────────────────────────────
    // BORDE / CAJA DEL GIZMO
    // ─────────────────────────────────────────────────────────────────────────
    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.color: stateRef.isInteracting
            ? Theme.accent
            : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
        border.width: Math.max(0.2, (stateRef.isInteracting ? 1.8 : 1.0) * root.gizmoScale)
        radius: Math.max(1, Math.round(4 * root.gizmoScale))
    }

    // Marcos de miembros individuales durante selección múltiple o selección de grupo
    Repeater {
        model: root.hasMultiSelection
            ? root.stateRef.selectedObjectIds
            : (root.isGroupSelected ? (root.stateRef.objects ? root.stateRef.objects.filter(function(o) { return o.groupId === root.stateRef.selectedObject.id }).map(function(o) { return o.id }) : []) : [])
        delegate: Item {
            id: memberHighlight
            required property string modelData
            readonly property var mObj: root.stateRef.getObjectById(modelData)
            visible: mObj !== null

            readonly property real grpScaleX: root.isGroupSelected ? (root.stateRef.scaleX * root.stateRef.uniformScale) : 1.0
            readonly property real grpScaleY: root.isGroupSelected ? (root.stateRef.scaleY * root.stateRef.uniformScale) : 1.0

            readonly property real mOx: mObj
                ? (root.isGroupSelected
                    ? Math.round(root.width / 2 + ((mObj.groupOffsetX ?? 0) * grpScaleX - (root.groupChildrenBounds ? root.groupChildrenBounds.centerOffsetX : 0)) * root.pScale * root.effMonitorScale)
                    : Math.round((mObj.posX_ratio ?? 0.5) * root.screenWidth))
                : 0
            readonly property real mOy: mObj
                ? (root.isGroupSelected
                    ? Math.round(root.height / 2 + ((mObj.groupOffsetY ?? 0) * grpScaleY - (root.groupChildrenBounds ? root.groupChildrenBounds.centerOffsetY : 0)) * root.pScale * root.effMonitorScale)
                    : Math.round((mObj.posY_ratio ?? 0.5) * root.screenHeight))
                : 0
            readonly property real mOw: mObj
                ? ((mObj.type === "group" ? (mObj.groupWidth || 200) : Math.max(30, (mObj.activeContentWidth > 0 ? mObj.activeContentWidth : (mObj.baseWidth || 320)) * (mObj.scaleX || 1.0) * (mObj.uniformScale || 1.0))) * grpScaleX * (root.isGroupSelected ? root.pScale * root.effMonitorScale : 1.0))
                : 30
            readonly property real mOh: mObj
                ? ((mObj.type === "group" ? (mObj.groupHeight || 200) : Math.max(30, (mObj.activeContentHeight > 0 ? mObj.activeContentHeight : (mObj.baseHeight || 130)) * (mObj.scaleY || 1.0) * (mObj.uniformScale || 1.0))) * grpScaleY * (root.isGroupSelected ? root.pScale * root.effMonitorScale : 1.0))
                : 30

            x: Math.round(root.isGroupSelected ? (mOx - mOw / 2) : ((mOx - mOw / 2) - root.x))
            y: Math.round(root.isGroupSelected ? (mOy - mOh / 2) : ((mOy - mOh / 2) - root.y))
            width: Math.round(mOw)
            height: Math.round(mOh)
            rotation: mObj ? (mObj.rotation ?? 0.0) : 0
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

    // ─────────────────────────────────────────────────────────────────────────
    // 1. CUERPO DE ARRASTRE CENTRAL (Move Position)
    // ─────────────────────────────────────────────────────────────────────────
    MouseArea {
        id: dragBody
        anchors.fill: parent
        anchors.margins: Math.min(12, Math.max(2, Math.round(Math.min(parent.width, parent.height) * 0.15)))
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        preventStealing: true

        property real startMouseX: 0
        property real startMouseY: 0
        property real startPosX: 0
        property real startPosY: 0
        property var startPositions: ({})

        onPressed: mouse => {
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
            startMouseX = gp.x
            startMouseY = gp.y
            startPosX = root.localBasePosX
            startPosY = root.localBasePosY
            root.stateRef.beginTransaction(I18n.t("lockscreen.editor.actions.move") || "Mover elemento")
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
                            groupOffsetY: o.groupOffsetY ?? 0
                        }
                    }
                }
            }
            startPositions = sp
        }

        onPositionChanged: mouse => {
            if (pressed) {
                var gp = root.mapToCanvas(dragBody, mouse.x, mouse.y)
                var dx = gp.x - startMouseX
                var dy = gp.y - startMouseY
                var rawX = startPosX + dx
                var rawY = startPosY + dy

                // Global compositor coordinates
                var originX = (root.screen && root.screen.x !== undefined) ? root.screen.x : 0
                var originY = (root.screen && root.screen.y !== undefined) ? root.screen.y : 0
                var globalX = originX + rawX
                var globalY = originY + rawY

                // Find screen containing (globalX, globalY)
                var targetScreen = root.screen
                if (Quickshell.screens && Quickshell.screens.length > 0) {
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
                        var cx = Math.max(sc.x, Math.min(sc.x + sc.width, globalX))
                        var cy = Math.max(sc.y, Math.min(sc.y + sc.height, globalY))
                        var dSq = (globalX - cx) * (globalX - cx) + (globalY - cy) * (globalY - cy)
                        if (dSq < minDistanceSq) {
                            minDistanceSq = dSq
                            targetScreen = sc
                        }
                    }
                }

                var tWidth = (targetScreen && targetScreen.width > 0) ? targetScreen.width : root.screenWidth
                var tHeight = (targetScreen && targetScreen.height > 0) ? targetScreen.height : root.screenHeight
                var tOriginX = (targetScreen && targetScreen.x !== undefined) ? targetScreen.x : originX
                var tOriginY = (targetScreen && targetScreen.y !== undefined) ? targetScreen.y : originY

                var localX = globalX - tOriginX
                var localY = globalY - tOriginY

                var snapped = root.checkSnapping(localX, localY, tWidth, tHeight)
                var newX = Math.round(snapped.x)
                var newY = Math.round(snapped.y)

                var newRatioX = Number((newX / tWidth).toFixed(4))
                var newRatioY = Number((newY / tHeight).toFixed(4))

                var isPrimary = (Quickshell.screens && Quickshell.screens.length > 0 && targetScreen === Quickshell.screens[0])
                var targetScreenId = isPrimary ? "primary" : (targetScreen ? (targetScreen.name || "primary") : "primary")

                if (targetScreen && root.stateRef.activeScreen !== targetScreen) {
                    root.stateRef.setActiveScreenDirectly(targetScreen)
                }

                if (root.stateRef.selectedObject) {
                    var curTs = root.stateRef.selectedObject.targetScreen ?? "all"
                    if (curTs !== "all" && curTs !== targetScreenId) {
                        root.stateRef.selectedObject.targetScreen = targetScreenId
                        root.stateRef.targetScreen = targetScreenId
                        if (root.stateRef.selectedObject.type === "group") {
                            for (var cIdx = 0; cIdx < root.stateRef.objects.length; cIdx++) {
                                if (root.stateRef.objects[cIdx].groupId === root.stateRef.selectedObject.id) {
                                    root.stateRef.objects[cIdx].targetScreen = targetScreenId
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
                            var pScaleX = pPos.scaleX <= 0.001 ? 1.0 : pPos.scaleX
                            var pScaleY = pPos.scaleY <= 0.001 ? 1.0 : pPos.scaleY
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
                    }
                    root.stateRef.selectedObject.posX_ratio = Number(newRatioX.toFixed(4))
                    root.stateRef.selectedObject.posY_ratio = Number(newRatioY.toFixed(4))
                    if (root.stateRef.selectedObject.type === "group") {
                        var grpRotRad = (root.stateRef.selectedObject.rotation ?? 0.0) * (Math.PI / 180.0)
                        var grpScX = (root.stateRef.selectedObject.scaleX ?? 1.0) * (root.stateRef.selectedObject.uniformScale ?? 1.0)
                        var grpScY = (root.stateRef.selectedObject.scaleY ?? 1.0) * (root.stateRef.selectedObject.uniformScale ?? 1.0)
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
                root.stateRef.posX = Math.round(newRatioX * root.stateRef.screenWidth)
                root.stateRef.posY = Math.round(newRatioY * root.stateRef.screenHeight)

                // Mover los demás objetos seleccionados proporcionalmente
                if (root.stateRef.selectedObjectIds && root.stateRef.selectedObjectIds.length > 1 && startPositions) {
                    var deltaRatioX = (newX - startPosX) / tWidth
                    var deltaRatioY = (newY - startPosY) / tHeight
                    var deltaPxX = dx
                    var deltaPxY = dy
                    var newObjs = root.stateRef.objects.slice()
                    for (var i = 0; i < newObjs.length; i++) {
                        var oId = newObjs[i].id
                        if (oId !== root.stateRef.selectedObjectId && newObjs[i].type !== "wallpaper_mask" && startPositions[oId]) {
                            newObjs[i] = Object.assign({}, newObjs[i])
                            var curTsMulti = newObjs[i].targetScreen ?? "all"
                            if (curTsMulti !== "all" && curTsMulti !== targetScreenId) {
                                newObjs[i].targetScreen = targetScreenId
                            }
                            if (newObjs[i].groupId) {
                                newObjs[i].groupOffsetX = Math.round(startPositions[oId].groupOffsetX + deltaPxX)
                                newObjs[i].groupOffsetY = Math.round(startPositions[oId].groupOffsetY + deltaPxY)
                            }
                            newObjs[i].posX_ratio = Number((startPositions[oId].x + deltaRatioX).toFixed(4))
                            newObjs[i].posY_ratio = Number((startPositions[oId].y + deltaRatioY).toFixed(4))
                        }
                    }
                    root.stateRef.objects = newObjs
                }
            }
        }

        onReleased: {
            root.stateRef.isInteracting = false
            root.stateRef.activeInteractionType = ""
            root.clearSnapFlags()
            root.stateRef.dragSpacingInfo = []
            startPositions = {}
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
            root.stateRef.commitObjectsNow()
            root.stateRef.endTransaction()
            root.stateRef.requestEditorFocus()
        }
        onCanceled: {
            root.stateRef.isInteracting = false
            root.stateRef.activeInteractionType = ""
            root.clearSnapFlags()
            root.stateRef.dragSpacingInfo = []
            startPositions = {}
            root.stateRef.cancelTransaction()
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 2. TIRADORES LATERALES (ESTIRAMIENTO / DEFORMACIÓN INDEPENDIENTE)
    // ─────────────────────────────────────────────────────────────────────────

    function restoreEdgeCenterPosition(origRatioX, origRatioY, origGOffX, origGOffY) {
        if (root.isGroupChild && root.parentGroup) {
            if (root.stateRef.selectedObject) {
                root.stateRef.selectedObject.groupOffsetX = origGOffX
                root.stateRef.selectedObject.groupOffsetY = origGOffY
            }
            root.stateRef.groupOffsetX = origGOffX
            root.stateRef.groupOffsetY = origGOffY
        }
        if (root.stateRef.selectedObject) {
            root.stateRef.selectedObject.posX_ratio = Number(origRatioX.toFixed(4))
            root.stateRef.selectedObject.posY_ratio = Number(origRatioY.toFixed(4))
        }
        root.stateRef.posX_ratio = Number(origRatioX.toFixed(4))
        root.stateRef.posY_ratio = Number(origRatioY.toFixed(4))
        var targetSW = (root.stateRef && root.stateRef.screenWidth > 0) ? root.stateRef.screenWidth : root.screenWidth
        var targetSH = (root.stateRef && root.stateRef.screenHeight > 0) ? root.stateRef.screenHeight : root.screenHeight
        root.stateRef.posX = Math.round(origRatioX * targetSW)
        root.stateRef.posY = Math.round(origRatioY * targetSH)
    }

    function applyEdgeCenterShift(origRatioX, origRatioY, origGOffX, origGOffY, localShiftX, localShiftY, rotRad) {
        var deltaScreenX = localShiftX * Math.cos(rotRad) - localShiftY * Math.sin(rotRad)
        var deltaScreenY = localShiftX * Math.sin(rotRad) + localShiftY * Math.cos(rotRad)

        if (root.isGroupChild && root.parentGroup) {
            var pRotRad = root.parentGroupRotation * (Math.PI / 180.0)
            var unrotDiffX = deltaScreenX * Math.cos(pRotRad) + deltaScreenY * Math.sin(pRotRad)
            var unrotDiffY = -deltaScreenX * Math.sin(pRotRad) + deltaScreenY * Math.cos(pRotRad)

            var gScaleX = root.effGroupScaleX > 0.001 ? root.effGroupScaleX : 1.0
            var gScaleY = root.effGroupScaleY > 0.001 ? root.effGroupScaleY : 1.0

            var newOffX = Math.round(origGOffX + unrotDiffX / gScaleX)
            var newOffY = Math.round(origGOffY + unrotDiffY / gScaleY)

            if (root.stateRef.selectedObject) {
                root.stateRef.selectedObject.groupOffsetX = newOffX
                root.stateRef.selectedObject.groupOffsetY = newOffY
            }
            root.stateRef.groupOffsetX = newOffX
            root.stateRef.groupOffsetY = newOffY
        }

        var startPxX = origRatioX * root.screenWidth
        var startPxY = origRatioY * root.screenHeight
        var newRatioX = (startPxX + deltaScreenX) / (root.screenWidth > 0 ? root.screenWidth : 1.0)
        var newRatioY = (startPxY + deltaScreenY) / (root.screenHeight > 0 ? root.screenHeight : 1.0)

        newRatioX = Math.max(-5.0, Math.min(5.0, newRatioX))
        newRatioY = Math.max(-5.0, Math.min(5.0, newRatioY))

        if (root.stateRef.selectedObject) {
            root.stateRef.selectedObject.posX_ratio = Number(newRatioX.toFixed(4))
            root.stateRef.selectedObject.posY_ratio = Number(newRatioY.toFixed(4))
        }
        root.stateRef.posX_ratio = Number(newRatioX.toFixed(4))
        root.stateRef.posY_ratio = Number(newRatioY.toFixed(4))
        var targetSW = (root.stateRef && root.stateRef.screenWidth > 0) ? root.stateRef.screenWidth : root.screenWidth
        var targetSH = (root.stateRef && root.stateRef.screenHeight > 0) ? root.stateRef.screenHeight : root.screenHeight
        root.stateRef.posX = Math.round(newRatioX * targetSW)
        root.stateRef.posY = Math.round(newRatioY * targetSH)
    }

    // Top Edge Handle (Estirar Alto / Scale Y)
    Rectangle {
        visible: (parent.width * root.zoomLevel) >= 42
        x: Math.round(parent.width / 2 - 14)
        y: -5
        width: 28
        height: 10
        radius: 3
        scale: root.gizmoScale
        transformOrigin: Item.Center
        color: topEdgeMa.pressed ? Theme.accent : Theme.surface
        border.color: Theme.accent
        border.width: 1

        MouseArea {
            id: topEdgeMa
            anchors.fill: parent
            anchors.margins: -4
            cursorShape: Qt.SizeVerCursor
            preventStealing: true
            property real startX: 0
            property real startY: 0
            property real origScaleY: 1.0
            property real startDim: 0
            property real origPosXRatio: 0.5
            property real origPosYRatio: 0.5
            property real origGroupOffX: 0
            property real origGroupOffY: 0

            function handlePress(mx, my, isShift, isCtrl) {
                var gp = root.mapToCanvas(topEdgeMa, mx, my)
                startX = gp.x
                startY = gp.y
                origScaleY = root.stateRef.scaleY
                startDim = root.curH
                origPosXRatio = root.stateRef.posX_ratio ?? 0.5
                origPosYRatio = root.stateRef.posY_ratio ?? 0.5
                origGroupOffX = root.stateRef.groupOffsetX ?? 0
                origGroupOffY = root.stateRef.groupOffsetY ?? 0
                root.stateRef.beginTransaction(I18n.t("lockscreen.editor.actions.resize") || "Ajustar dimensiones")
                root.stateRef.isInteracting = true
                root.stateRef.activeInteractionType = "stretch"
            }

            function handleMove(mx, my, isShift, isCtrl) {
                var gp = root.mapToCanvas(topEdgeMa, mx, my)
                var dx = gp.x - startX
                var dy = gp.y - startY
                var rotRad = (root.rotation ?? 0.0) * (Math.PI / 180.0)
                var localDeltaY = -dx * Math.sin(rotRad) + dy * Math.cos(rotRad)
                var rawDeltaPx = -localDeltaY
                var unitPxY = (root.effBaseH * (root.isGroupChild ? root.effGroupScaleY : 1.0) * (root.stateRef.uniformScale ?? 1.0) * root.pScale * root.effMonitorScale)
                if (unitPxY <= 0.0001) unitPxY = 1.0

                var effectiveShift = !!(isShift || (root.stateRef && root.stateRef.shiftPressed))
                var effectiveCtrl = !!(isCtrl || (root.stateRef && root.stateRef.ctrlPressed))

                if (root.isMediaTrackInfo) {
                    var unitBaseY = (root.isGroupChild ? root.effGroupScaleY : 1.0) * (root.stateRef.uniformScale ?? 1.0) * root.pScale * root.effMonitorScale * (root.stateRef.scaleY ?? 1.0)
                    if (unitBaseY <= 0.0001) unitBaseY = 1.0
                    var targetDim = effectiveShift
                        ? Math.max(14, Math.round(startDim + Math.round(rawDeltaPx)))
                        : Math.max(14, startDim + rawDeltaPx)
                    var deltaH = targetDim - startDim
                    var newBaseH = Math.max(14, Math.round(targetDim / unitBaseY))
                    root.stateRef.baseHeight = newBaseH
                    root.stateRef.activeContentHeight = newBaseH

                    if (effectiveCtrl) {
                        root.restoreEdgeCenterPosition(origPosXRatio, origPosYRatio, origGroupOffX, origGroupOffY)
                    } else {
                        var localShiftX = 0.0
                        var localShiftY = -deltaH / 2.0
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
                        var newScale = Math.max(0.001, Math.min(100.0, targetDim / unitPxY))
                        root.stateRef.scaleY = Number(newScale.toFixed(4))
                    } else {
                        var denomY = unitPxY / 2.0
                        var deltaFactor = rawDeltaPx / denomY
                        var newScale = Math.max(0.02, Math.min(100.0, origScaleY + deltaFactor))
                        root.stateRef.scaleY = Number(newScale.toFixed(3))
                    }
                } else {
                    // Modo por defecto Figma: anclaje de borde opuesto (borde inferior fijo)
                    var targetDim = effectiveShift
                        ? Math.max(2, Math.round(startDim + Math.round(rawDeltaPx)))
                        : Math.max(2, startDim + rawDeltaPx)
                    var deltaH = targetDim - startDim
                    var newScale = Math.max(0.001, Math.min(100.0, targetDim / unitPxY))
                    root.stateRef.scaleY = Number(newScale.toFixed(effectiveShift ? 4 : 3))

                    var localShiftX = 0.0
                    var localShiftY = -deltaH / 2.0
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

    // Bottom Edge Handle (Estirar Alto / Scale Y)
    Rectangle {
        visible: (parent.width * root.zoomLevel) >= 42
        x: Math.round(parent.width / 2 - 14)
        y: parent.height - 5
        width: 28
        height: 10
        radius: 3
        scale: root.gizmoScale
        transformOrigin: Item.Center
        color: bottomEdgeMa.pressed ? Theme.accent : Theme.surface
        border.color: Theme.accent
        border.width: 1

        MouseArea {
            id: bottomEdgeMa
            anchors.fill: parent
            anchors.margins: -4
            cursorShape: Qt.SizeVerCursor
            preventStealing: true
            property real startX: 0
            property real startY: 0
            property real origScaleY: 1.0
            property real startDim: 0
            property real origPosXRatio: 0.5
            property real origPosYRatio: 0.5
            property real origGroupOffX: 0
            property real origGroupOffY: 0

            function handlePress(mx, my, isShift, isCtrl) {
                var gp = root.mapToCanvas(bottomEdgeMa, mx, my)
                startX = gp.x
                startY = gp.y
                origScaleY = root.stateRef.scaleY
                startDim = root.curH
                origPosXRatio = root.stateRef.posX_ratio ?? 0.5
                origPosYRatio = root.stateRef.posY_ratio ?? 0.5
                origGroupOffX = root.stateRef.groupOffsetX ?? 0
                origGroupOffY = root.stateRef.groupOffsetY ?? 0
                root.stateRef.beginTransaction(I18n.t("lockscreen.editor.actions.resize") || "Ajustar dimensiones")
                root.stateRef.isInteracting = true
                root.stateRef.activeInteractionType = "stretch"
            }

            function handleMove(mx, my, isShift, isCtrl) {
                var gp = root.mapToCanvas(bottomEdgeMa, mx, my)
                var dx = gp.x - startX
                var dy = gp.y - startY
                var rotRad = (root.rotation ?? 0.0) * (Math.PI / 180.0)
                var localDeltaY = -dx * Math.sin(rotRad) + dy * Math.cos(rotRad)
                var rawDeltaPx = localDeltaY
                var unitPxY = (root.effBaseH * (root.isGroupChild ? root.effGroupScaleY : 1.0) * (root.stateRef.uniformScale ?? 1.0) * root.pScale * root.effMonitorScale)
                if (unitPxY <= 0.0001) unitPxY = 1.0

                var effectiveShift = !!(isShift || (root.stateRef && root.stateRef.shiftPressed))
                var effectiveCtrl = !!(isCtrl || (root.stateRef && root.stateRef.ctrlPressed))

                if (root.isMediaTrackInfo) {
                    var unitBaseY = (root.isGroupChild ? root.effGroupScaleY : 1.0) * (root.stateRef.uniformScale ?? 1.0) * root.pScale * root.effMonitorScale * (root.stateRef.scaleY ?? 1.0)
                    if (unitBaseY <= 0.0001) unitBaseY = 1.0
                    var targetDim = effectiveShift
                        ? Math.max(14, Math.round(startDim + Math.round(rawDeltaPx)))
                        : Math.max(14, startDim + rawDeltaPx)
                    var deltaH = targetDim - startDim
                    var newBaseH = Math.max(14, Math.round(targetDim / unitBaseY))
                    root.stateRef.baseHeight = newBaseH
                    root.stateRef.activeContentHeight = newBaseH

                    if (effectiveCtrl) {
                        root.restoreEdgeCenterPosition(origPosXRatio, origPosYRatio, origGroupOffX, origGroupOffY)
                    } else {
                        var localShiftX = 0.0
                        var localShiftY = +deltaH / 2.0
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
                        var newScale = Math.max(0.001, Math.min(100.0, targetDim / unitPxY))
                        root.stateRef.scaleY = Number(newScale.toFixed(4))
                    } else {
                        var denomY = unitPxY / 2.0
                        var deltaFactor = rawDeltaPx / denomY
                        var newScale = Math.max(0.02, Math.min(100.0, origScaleY + deltaFactor))
                        root.stateRef.scaleY = Number(newScale.toFixed(3))
                    }
                } else {
                    // Modo por defecto Figma: anclaje de borde opuesto (borde superior fijo)
                    var targetDim = effectiveShift
                        ? Math.max(2, Math.round(startDim + Math.round(rawDeltaPx)))
                        : Math.max(2, startDim + rawDeltaPx)
                    var deltaH = targetDim - startDim
                    var newScale = Math.max(0.001, Math.min(100.0, targetDim / unitPxY))
                    root.stateRef.scaleY = Number(newScale.toFixed(effectiveShift ? 4 : 3))

                    var localShiftX = 0.0
                    var localShiftY = +deltaH / 2.0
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

    // Left Edge Handle (Estirar Ancho / Scale X)
    Rectangle {
        visible: (parent.height * root.zoomLevel) >= 42
        x: -5
        y: Math.round(parent.height / 2 - 14)
        width: 10
        height: 28
        radius: 3
        scale: root.gizmoScale
        transformOrigin: Item.Center
        color: leftEdgeMa.pressed ? Theme.accent : Theme.surface
        border.color: Theme.accent
        border.width: 1

        MouseArea {
            id: leftEdgeMa
            anchors.fill: parent
            anchors.margins: -4
            cursorShape: Qt.SizeHorCursor
            preventStealing: true
            property real startX: 0
            property real startY: 0
            property real origScaleX: 1.0
            property real startDim: 0
            property real origPosXRatio: 0.5
            property real origPosYRatio: 0.5
            property real origGroupOffX: 0
            property real origGroupOffY: 0

            function handlePress(mx, my, isShift, isCtrl) {
                var gp = root.mapToCanvas(leftEdgeMa, mx, my)
                startX = gp.x
                startY = gp.y
                origScaleX = root.stateRef.scaleX
                startDim = root.curW
                origPosXRatio = root.stateRef.posX_ratio ?? 0.5
                origPosYRatio = root.stateRef.posY_ratio ?? 0.5
                origGroupOffX = root.stateRef.groupOffsetX ?? 0
                origGroupOffY = root.stateRef.groupOffsetY ?? 0
                root.stateRef.beginTransaction(I18n.t("lockscreen.editor.actions.resize") || "Ajustar dimensiones")
                root.stateRef.isInteracting = true
                root.stateRef.activeInteractionType = "stretch"
            }

            function handleMove(mx, my, isShift, isCtrl) {
                var gp = root.mapToCanvas(leftEdgeMa, mx, my)
                var dx = gp.x - startX
                var dy = gp.y - startY
                var rotRad = (root.rotation ?? 0.0) * (Math.PI / 180.0)
                var localDeltaX = dx * Math.cos(rotRad) + dy * Math.sin(rotRad)
                var rawDeltaPx = -localDeltaX
                var unitPxX = (root.effBaseW * (root.isGroupChild ? root.effGroupScaleX : 1.0) * (root.stateRef.uniformScale ?? 1.0) * root.pScale * root.effMonitorScale)
                if (unitPxX <= 0.0001) unitPxX = 1.0

                var effectiveShift = !!(isShift || (root.stateRef && root.stateRef.shiftPressed))
                var effectiveCtrl = !!(isCtrl || (root.stateRef && root.stateRef.ctrlPressed))

                if (root.isMediaTrackInfo) {
                    var unitBaseX = (root.isGroupChild ? root.effGroupScaleX : 1.0) * (root.stateRef.uniformScale ?? 1.0) * root.pScale * root.effMonitorScale * (root.stateRef.scaleX ?? 1.0)
                    if (unitBaseX <= 0.0001) unitBaseX = 1.0
                    var targetDim = effectiveShift
                        ? Math.max(20, Math.round(startDim + Math.round(rawDeltaPx)))
                        : Math.max(20, startDim + rawDeltaPx)
                    var deltaW = targetDim - startDim
                    var newBaseW = Math.max(20, Math.round(targetDim / unitBaseX))
                    root.stateRef.baseWidth = newBaseW
                    root.stateRef.activeContentWidth = newBaseW

                    if (effectiveCtrl) {
                        root.restoreEdgeCenterPosition(origPosXRatio, origPosYRatio, origGroupOffX, origGroupOffY)
                    } else {
                        var localShiftX = -deltaW / 2.0
                        var localShiftY = 0.0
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
                        var newScale = Math.max(0.001, Math.min(100.0, targetDim / unitPxX))
                        root.stateRef.scaleX = Number(newScale.toFixed(4))
                    } else {
                        var denomX = unitPxX / 2.0
                        var deltaFactor = rawDeltaPx / denomX
                        var newScale = Math.max(0.02, Math.min(100.0, origScaleX + deltaFactor))
                        root.stateRef.scaleX = Number(newScale.toFixed(3))
                    }
                } else {
                    // Modo por defecto Figma: anclaje de borde opuesto (borde derecho fijo)
                    var targetDim = effectiveShift
                        ? Math.max(2, Math.round(startDim + Math.round(rawDeltaPx)))
                        : Math.max(2, startDim + rawDeltaPx)
                    var deltaW = targetDim - startDim
                    var newScale = Math.max(0.001, Math.min(100.0, targetDim / unitPxX))
                    root.stateRef.scaleX = Number(newScale.toFixed(effectiveShift ? 4 : 3))

                    var localShiftX = -deltaW / 2.0
                    var localShiftY = 0.0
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

    // Right Edge Handle (Estirar Ancho / Scale X)
    Rectangle {
        visible: (parent.height * root.zoomLevel) >= 42
        x: parent.width - 5
        y: Math.round(parent.height / 2 - 14)
        width: 10
        height: 28
        radius: 3
        scale: root.gizmoScale
        transformOrigin: Item.Center
        color: rightEdgeMa.pressed ? Theme.accent : Theme.surface
        border.color: Theme.accent
        border.width: 1

        MouseArea {
            id: rightEdgeMa
            anchors.fill: parent
            anchors.margins: -4
            cursorShape: Qt.SizeHorCursor
            preventStealing: true
            property real startX: 0
            property real startY: 0
            property real origScaleX: 1.0
            property real startDim: 0
            property real origPosXRatio: 0.5
            property real origPosYRatio: 0.5
            property real origGroupOffX: 0
            property real origGroupOffY: 0

            function handlePress(mx, my, isShift, isCtrl) {
                var gp = root.mapToCanvas(rightEdgeMa, mx, my)
                startX = gp.x
                startY = gp.y
                origScaleX = root.stateRef.scaleX
                startDim = root.curW
                origPosXRatio = root.stateRef.posX_ratio ?? 0.5
                origPosYRatio = root.stateRef.posY_ratio ?? 0.5
                origGroupOffX = root.stateRef.groupOffsetX ?? 0
                origGroupOffY = root.stateRef.groupOffsetY ?? 0
                root.stateRef.beginTransaction(I18n.t("lockscreen.editor.actions.resize") || "Ajustar dimensiones")
                root.stateRef.isInteracting = true
                root.stateRef.activeInteractionType = "stretch"
            }

            function handleMove(mx, my, isShift, isCtrl) {
                var gp = root.mapToCanvas(rightEdgeMa, mx, my)
                var dx = gp.x - startX
                var dy = gp.y - startY
                var rotRad = (root.rotation ?? 0.0) * (Math.PI / 180.0)
                var localDeltaX = dx * Math.cos(rotRad) + dy * Math.sin(rotRad)
                var rawDeltaPx = localDeltaX
                var unitPxX = (root.effBaseW * (root.isGroupChild ? root.effGroupScaleX : 1.0) * (root.stateRef.uniformScale ?? 1.0) * root.pScale * root.effMonitorScale)
                if (unitPxX <= 0.0001) unitPxX = 1.0

                var effectiveShift = !!(isShift || (root.stateRef && root.stateRef.shiftPressed))
                var effectiveCtrl = !!(isCtrl || (root.stateRef && root.stateRef.ctrlPressed))

                if (root.isMediaTrackInfo) {
                    var unitBaseX = (root.isGroupChild ? root.effGroupScaleX : 1.0) * (root.stateRef.uniformScale ?? 1.0) * root.pScale * root.effMonitorScale * (root.stateRef.scaleX ?? 1.0)
                    if (unitBaseX <= 0.0001) unitBaseX = 1.0
                    var targetDim = effectiveShift
                        ? Math.max(20, Math.round(startDim + Math.round(rawDeltaPx)))
                        : Math.max(20, startDim + rawDeltaPx)
                    var deltaW = targetDim - startDim
                    var newBaseW = Math.max(20, Math.round(targetDim / unitBaseX))
                    root.stateRef.baseWidth = newBaseW
                    root.stateRef.activeContentWidth = newBaseW

                    if (effectiveCtrl) {
                        root.restoreEdgeCenterPosition(origPosXRatio, origPosYRatio, origGroupOffX, origGroupOffY)
                    } else {
                        var localShiftX = +deltaW / 2.0
                        var localShiftY = 0.0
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
                        var newScale = Math.max(0.001, Math.min(100.0, targetDim / unitPxX))
                        root.stateRef.scaleX = Number(newScale.toFixed(4))
                    } else {
                        var denomX = unitPxX / 2.0
                        var deltaFactor = rawDeltaPx / denomX
                        var newScale = Math.max(0.02, Math.min(100.0, origScaleX + deltaFactor))
                        root.stateRef.scaleX = Number(newScale.toFixed(3))
                    }
                } else {
                    // Modo por defecto Figma: anclaje de borde opuesto (borde izquierdo fijo)
                    var targetDim = effectiveShift
                        ? Math.max(2, Math.round(startDim + Math.round(rawDeltaPx)))
                        : Math.max(2, startDim + rawDeltaPx)
                    var deltaW = targetDim - startDim
                    var newScale = Math.max(0.001, Math.min(100.0, targetDim / unitPxX))
                    root.stateRef.scaleX = Number(newScale.toFixed(effectiveShift ? 4 : 3))

                    var localShiftX = +deltaW / 2.0
                    var localShiftY = 0.0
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

    // ─────────────────────────────────────────────────────────────────────────
    // 3. TIRADORES DE ESQUINA (REDIMENSIONADO / ESCALA FIGMA CON / SIN SHIFT)
    // ─────────────────────────────────────────────────────────────────────────
    component CornerHandle: Rectangle {
        id: handle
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
            anchors.margins: Math.min(root.width, root.height) < 32 ? -2 : -6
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
                root.stateRef.beginTransaction(I18n.t("lockscreen.editor.actions.scale") || "Escalar elemento")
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

    // ─────────────────────────────────────────────────────────────────────────
    // 3.B. TIRADORES INTERACTIVOS DE PARÁMETROS GEOMÉTRICOS (ESTILO FIGMA)
    // ─────────────────────────────────────────────────────────────────────────
    readonly property bool isCircleShape: root.stateRef.selectedObject && root.stateRef.selectedObject.type === "shape" && (root.stateRef.shapeType === "circle" || root.stateRef.selectedObject.shapeType === "circle")
    readonly property bool isPolygonShape: root.stateRef.selectedObject && root.stateRef.selectedObject.type === "shape" && (root.stateRef.shapeType === "triangle" || root.stateRef.shapeType === "polygon" || root.stateRef.selectedObject.shapeType === "triangle" || root.stateRef.selectedObject.shapeType === "polygon")
    readonly property bool isStarShape: root.stateRef.selectedObject && root.stateRef.selectedObject.type === "shape" && (root.stateRef.shapeType === "star" || root.stateRef.selectedObject.shapeType === "star")
    readonly property bool isRectShape: root.stateRef.selectedObject && (root.stateRef.selectedObject.type === "shape" || root.stateRef.selectedObject.type === "media_art") && !root.isCircleShape && !root.isPolygonShape && !root.isStarShape

    readonly property real gizmoCenterX: root.width / 2.0
    readonly property real gizmoCenterY: root.height / 2.0
    readonly property real gizmoRadiusX: root.width / 2.0
    readonly property real gizmoRadiusY: root.height / 2.0

    readonly property real radiusHandleInset: Math.max(12 * root.gizmoScale, Math.min(32 * root.gizmoScale, Math.min(parent.width, parent.height) * 0.14))

    // ── RECTÁNGULO: Tiradores de Radio de Esquina ──
    component RadiusHandle: Rectangle {
        id: rHandle
        property string corner: "tl" // "tl", "tr", "br", "bl"
        visible: root.isRectShape && Math.min(parent.width, parent.height) >= 54 * root.gizmoScale
        width: 8
        height: 8
        radius: 4
        color: rHandleMa.pressed ? Theme.warning : Theme.accent
        border.color: "#ffffff"
        border.width: 1
        z: 10
        scale: (rHandleMa.pressed ? 1.5 : (rHandleHov.hovered ? 1.3 : 1.0)) * root.gizmoScale
        transformOrigin: Item.Center
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 100; easing.type: Easing.OutBack }
        }

        HoverHandler { id: rHandleHov }

        MouseArea {
            id: rHandleMa
            anchors.fill: parent
            anchors.margins: -6
            enabled: rHandle.visible
            cursorShape: Qt.PointingHandCursor
            preventStealing: true
            property real startX: 0
            property real startY: 0
            property real origRadius: 0

            onPressed: mouse => {
                var gp = root.mapToCanvas(rHandleMa, mouse.x, mouse.y)
                startX = gp.x
                startY = gp.y
                origRadius = root.stateRef.radiusIndependent
                    ? (corner === "tl" ? root.stateRef.radiusTopLeft : (corner === "tr" ? root.stateRef.radiusTopRight : (corner === "br" ? root.stateRef.radiusBottomRight : root.stateRef.radiusBottomLeft)))
                    : root.stateRef.radiusUniform
                root.stateRef.beginTransaction(I18n.t("lockscreen.editor.actions.corner_radius") || "Radio de esquinas")
                root.stateRef.isInteracting = true
                root.stateRef.activeInteractionType = "radius"
            }

            onPositionChanged: mouse => {
                if (pressed) {
                    var gp = root.mapToCanvas(rHandleMa, mouse.x, mouse.y)
                    var rotRad = (root.rotation ?? 0.0) * (Math.PI / 180.0)
                    var ldx = (gp.x - startX) * Math.cos(rotRad) + (gp.y - startY) * Math.sin(rotRad)
                    var ldy = -(gp.x - startX) * Math.sin(rotRad) + (gp.y - startY) * Math.cos(rotRad)
                    var delta = 0
                    if (corner === "tl") delta = ldx + ldy
                    else if (corner === "tr") delta = -ldx + ldy
                    else if (corner === "br") delta = -ldx - ldy
                    else if (corner === "bl") delta = ldx - ldy

                    var maxR = Math.min(root.curW, root.curH) / 2
                    var newR = Math.max(0, Math.min(maxR, origRadius + delta * 0.5))

                    if (root.stateRef.radiusIndependent) {
                        root.stateRef.setCornerRadius(corner, newR)
                    } else {
                        root.stateRef.setUniformRadius(newR)
                    }
                }
            }

            onReleased: {
                root.stateRef.isInteracting = false
                root.stateRef.activeInteractionType = ""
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

    // Puntos de radio interiores en las 4 esquinas del rectángulo
    RadiusHandle { x: root.radiusHandleInset - 4; y: root.radiusHandleInset - 4; corner: "tl" }
    RadiusHandle { x: parent.width - root.radiusHandleInset - 4; y: root.radiusHandleInset - 4; corner: "tr" }
    RadiusHandle { x: parent.width - root.radiusHandleInset - 4; y: parent.height - root.radiusHandleInset - 4; corner: "br" }
    RadiusHandle { x: root.radiusHandleInset - 4; y: parent.height - root.radiusHandleInset - 4; corner: "bl" }

    // ── CÍRCULO: Tirador de Barrido / Apertura de Arco (Sweep) ──
    Rectangle {
        id: circleSweepHandle
        visible: root.isCircleShape
        readonly property real endDeg: ((root.stateRef.circleStart ?? 0.0) + (root.stateRef.circleSweep ?? 360.0)) % 360.0
        readonly property real aEnd: (endDeg - 90.0) * (Math.PI / 180.0)
        x: Math.round(root.gizmoCenterX + root.gizmoRadiusX * Math.cos(aEnd) - 4)
        y: Math.round(root.gizmoCenterY + root.gizmoRadiusY * Math.sin(aEnd) - 4)
        width: 8; height: 8; radius: 4
        color: cshMa.pressed ? Theme.warning : Theme.color1
        border.color: "#ffffff"; border.width: 1
        z: 10
        scale: (cshMa.pressed ? 1.5 : (cshHov.hovered ? 1.3 : 1.0)) * root.gizmoScale
        transformOrigin: Item.Center
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 100; easing.type: Easing.OutBack }
        }
        HoverHandler { id: cshHov }
        MouseArea {
            id: cshMa
            anchors.fill: parent; anchors.margins: -6
            cursorShape: Qt.PointingHandCursor; preventStealing: true
            onPressed: {
                root.stateRef.beginTransaction(I18n.t("lockscreen.editor.actions.circle_sweep") || "Apertura de arco")
                root.stateRef.isInteracting = true
                root.stateRef.activeInteractionType = "circle_sweep"
            }
            onPositionChanged: mouse => {
                if (pressed) {
                    var gp = mapToItem(null, mouse.x, mouse.y)
                    var centerGlobal = root.mapToItem(null, root.gizmoCenterX, root.gizmoCenterY)
                    var dx = gp.x - centerGlobal.x
                    var dy = gp.y - centerGlobal.y
                    var rotRad = (root.rotation ?? 0.0) * (Math.PI / 180.0)
                    var localX = dx * Math.cos(rotRad) + dy * Math.sin(rotRad)
                    var localY = -dx * Math.sin(rotRad) + dy * Math.cos(rotRad)

                    var curDeg = (Math.atan2(localY, localX) * (180.0 / Math.PI) + 90.0) % 360.0
                    if (curDeg < 0) curDeg += 360.0

                    var start = ((root.stateRef.circleStart ?? 0.0) % 360.0 + 360.0) % 360.0
                    var sweep = curDeg - start
                    while (sweep <= 0) sweep += 360.0

                    if (sweep >= 355.0 || sweep <= 5.0) {
                        sweep = 360.0
                    } else if (root.stateRef.shiftPressed) {
                        sweep = Math.round(sweep / 15.0) * 15.0
                        if (sweep < 1) sweep = 15
                        if (sweep > 360) sweep = 360
                    }
                    root.stateRef.circleSweep = Number(Math.max(1.0, Math.min(360.0, sweep)).toFixed(1))
                }
            }
            onReleased: {
                root.stateRef.isInteracting = false
                root.stateRef.activeInteractionType = ""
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

    // ── CÍRCULO: Tirador de Ángulo Inicial (Start) ──
    Rectangle {
        id: circleStartHandle
        visible: root.isCircleShape && ((root.stateRef.circleSweep ?? 360.0) < 359.5 || (root.stateRef.circleRatio ?? 0.0) > 0.01)
        readonly property real startDeg: ((root.stateRef.circleStart ?? 0.0) % 360.0 + 360.0) % 360.0
        readonly property real aStart: (startDeg - 90.0) * (Math.PI / 180.0)
        x: Math.round(root.gizmoCenterX + root.gizmoRadiusX * Math.cos(aStart) - 4)
        y: Math.round(root.gizmoCenterY + root.gizmoRadiusY * Math.sin(aStart) - 4)
        width: 8; height: 8; radius: 4
        color: csthMa.pressed ? Theme.warning : Theme.accent
        border.color: "#ffffff"; border.width: 1
        z: 10
        scale: (csthMa.pressed ? 1.5 : (csthHov.hovered ? 1.3 : 1.0)) * root.gizmoScale
        transformOrigin: Item.Center
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 100; easing.type: Easing.OutBack }
        }
        HoverHandler { id: csthHov }
        MouseArea {
            id: csthMa
            anchors.fill: parent; anchors.margins: -6
            cursorShape: Qt.PointingHandCursor; preventStealing: true
            onPressed: {
                root.stateRef.beginTransaction(I18n.t("lockscreen.editor.actions.circle_start") || "Ángulo inicial de círculo")
                root.stateRef.isInteracting = true
                root.stateRef.activeInteractionType = "circle_start"
            }
            onPositionChanged: mouse => {
                if (pressed) {
                    var gp = mapToItem(null, mouse.x, mouse.y)
                    var centerGlobal = root.mapToItem(null, root.gizmoCenterX, root.gizmoCenterY)
                    var dx = gp.x - centerGlobal.x
                    var dy = gp.y - centerGlobal.y
                    var rotRad = (root.rotation ?? 0.0) * (Math.PI / 180.0)
                    var localX = dx * Math.cos(rotRad) + dy * Math.sin(rotRad)
                    var localY = -dx * Math.sin(rotRad) + dy * Math.cos(rotRad)

                    var curDeg = (Math.atan2(localY, localX) * (180.0 / Math.PI) + 90.0) % 360.0
                    if (curDeg < 0) curDeg += 360.0

                    if (root.stateRef.shiftPressed) {
                        curDeg = Math.round(curDeg / 15.0) * 15.0
                        curDeg = curDeg % 360.0
                    }
                    root.stateRef.circleStart = Number(curDeg.toFixed(1))
                }
            }
            onReleased: {
                root.stateRef.isInteracting = false
                root.stateRef.activeInteractionType = ""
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

    // ── CÍRCULO: Tirador de Radio Interior / Agujero de Dona (Ratio) ──
    Rectangle {
        id: circleRatioHandle
        visible: root.isCircleShape
        readonly property real midDeg: ((root.stateRef.circleStart ?? 0.0) + (root.stateRef.circleSweep ?? 360.0) / 2.0)
        readonly property real aMid: (midDeg - 90.0) * (Math.PI / 180.0)
        readonly property real cr: root.stateRef.circleRatio ?? 0.0
        x: Math.round(root.gizmoCenterX + (root.gizmoRadiusX * cr) * Math.cos(aMid) - 4)
        y: Math.round(root.gizmoCenterY + (root.gizmoRadiusY * cr) * Math.sin(aMid) - 4)
        width: 8; height: 8; radius: 4
        color: crhMa.pressed ? Theme.warning : Theme.color2
        border.color: "#ffffff"; border.width: 1
        z: 10
        scale: (crhMa.pressed ? 1.5 : (crhHov.hovered ? 1.3 : 1.0)) * root.gizmoScale
        transformOrigin: Item.Center
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 100; easing.type: Easing.OutBack }
        }
        HoverHandler { id: crhHov }
        MouseArea {
            id: crhMa
            anchors.fill: parent; anchors.margins: -6
            cursorShape: Qt.PointingHandCursor; preventStealing: true
            onPressed: {
                root.stateRef.beginTransaction(I18n.t("lockscreen.editor.actions.circle_ratio") || "Radio interior de círculo")
                root.stateRef.isInteracting = true
                root.stateRef.activeInteractionType = "circle_ratio"
            }
            onPositionChanged: mouse => {
                if (pressed) {
                    var gp = mapToItem(null, mouse.x, mouse.y)
                    var centerGlobal = root.mapToItem(null, root.gizmoCenterX, root.gizmoCenterY)
                    var dx = gp.x - centerGlobal.x
                    var dy = gp.y - centerGlobal.y
                    var rotRad = (root.rotation ?? 0.0) * (Math.PI / 180.0)
                    var localX = dx * Math.cos(rotRad) + dy * Math.sin(rotRad)
                    var localY = -dx * Math.sin(rotRad) + dy * Math.cos(rotRad)

                    var normX = root.gizmoRadiusX > 0 ? (localX / root.gizmoRadiusX) : 0
                    var normY = root.gizmoRadiusY > 0 ? (localY / root.gizmoRadiusY) : 0
                    var distRatio = Math.sqrt(normX * normX + normY * normY)

                    if (distRatio < 0.04) {
                        distRatio = 0.0
                    } else if (distRatio > 0.95) {
                        distRatio = 0.95
                    }

                    if (root.stateRef.shiftPressed) {
                        distRatio = Math.round(distRatio * 20.0) / 20.0
                    }
                    root.stateRef.circleRatio = Number(distRatio.toFixed(3))
                }
            }
            onReleased: {
                root.stateRef.isInteracting = false
                root.stateRef.activeInteractionType = ""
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

    // ── POLÍGONO: Tirador de Radio de Esquinas ──
    Rectangle {
        id: polyRadiusHandle
        visible: root.isPolygonShape
        readonly property real maxR: Math.min(root.gizmoRadiusX, root.gizmoRadiusY) * 0.45
        readonly property real cr: Math.max(0.0, Math.min(maxR, root.stateRef.polygonRadius ?? 0.0))
        readonly property real crOffset: 14.0 + (maxR > 0 ? (cr / maxR) * (root.gizmoRadiusY * 0.5) : 0.0)
        x: Math.round(root.gizmoCenterX - 4)
        y: Math.round((root.gizmoCenterY - root.gizmoRadiusY) + crOffset - 4)
        width: 8; height: 8; radius: 4
        color: prhMa.pressed ? Theme.warning : Theme.accent
        border.color: "#ffffff"; border.width: 1
        z: 10
        scale: (prhMa.pressed ? 1.5 : (prhHov.hovered ? 1.3 : 1.0)) * root.gizmoScale
        transformOrigin: Item.Center
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 100; easing.type: Easing.OutBack }
        }
        HoverHandler { id: prhHov }
        MouseArea {
            id: prhMa
            anchors.fill: parent; anchors.margins: -6
            cursorShape: Qt.PointingHandCursor; preventStealing: true
            property real startX: 0
            property real startY: 0
            property real origRadius: 0
            onPressed: mouse => {
                var gp = root.mapToCanvas(prhMa, mouse.x, mouse.y)
                startX = gp.x
                startY = gp.y
                origRadius = root.stateRef.polygonRadius ?? 0.0
                root.stateRef.beginTransaction(I18n.t("lockscreen.editor.actions.poly_radius") || "Radio de esquinas polígono")
                root.stateRef.isInteracting = true
                root.stateRef.activeInteractionType = "poly_radius"
            }
            onPositionChanged: mouse => {
                if (pressed) {
                    var gp = root.mapToCanvas(prhMa, mouse.x, mouse.y)
                    var rotRad = (root.rotation ?? 0.0) * (Math.PI / 180.0)
                    var gdx = gp.x - startX
                    var gdy = gp.y - startY
                    var ldy = -gdx * Math.sin(rotRad) + gdy * Math.cos(rotRad)

                    var maxAllowed = Math.min(root.curW, root.curH) * 0.45
                    var newR = Math.max(0.0, Math.min(maxAllowed, origRadius + ldy * 0.8))
                    root.stateRef.polygonRadius = Number(newR.toFixed(1))
                }
            }
            onReleased: {
                root.stateRef.isInteracting = false
                root.stateRef.activeInteractionType = ""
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

    // ── POLÍGONO: Tirador de Cantidad de Lados (Sides / Count) ──
    Rectangle {
        id: polySidesHandle
        visible: root.isPolygonShape
        readonly property int sides: Math.max(3, root.stateRef.polygonSides ?? 3)
        readonly property real a1: -Math.PI / 2.0 + (2.0 * Math.PI / sides)
        x: Math.round(root.gizmoCenterX + root.gizmoRadiusX * Math.cos(a1) - 4)
        y: Math.round(root.gizmoCenterY + root.gizmoRadiusY * Math.sin(a1) - 4)
        width: 8; height: 8; radius: 4
        color: pshMa.pressed ? Theme.warning : Theme.color3
        border.color: "#ffffff"; border.width: 1
        z: 10
        scale: (pshMa.pressed ? 1.5 : (pshHov.hovered ? 1.3 : 1.0)) * root.gizmoScale
        transformOrigin: Item.Center
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 100; easing.type: Easing.OutBack }
        }
        HoverHandler { id: pshHov }
        MouseArea {
            id: pshMa
            anchors.fill: parent; anchors.margins: -6
            cursorShape: Qt.PointingHandCursor; preventStealing: true
            onPressed: {
                root.stateRef.beginTransaction(I18n.t("lockscreen.editor.actions.poly_sides") || "Cantidad de lados")
                root.stateRef.isInteracting = true
                root.stateRef.activeInteractionType = "poly_sides"
            }
            onPositionChanged: mouse => {
                if (pressed) {
                    var gp = mapToItem(null, mouse.x, mouse.y)
                    var centerGlobal = root.mapToItem(null, root.gizmoCenterX, root.gizmoCenterY)
                    var dx = gp.x - centerGlobal.x
                    var dy = gp.y - centerGlobal.y
                    var rotRad = (root.rotation ?? 0.0) * (Math.PI / 180.0)
                    var localX = dx * Math.cos(rotRad) + dy * Math.sin(rotRad)
                    var localY = -dx * Math.sin(rotRad) + dy * Math.cos(rotRad)

                    var curDeg = (Math.atan2(localY, localX) * (180.0 / Math.PI) + 90.0) % 360.0
                    if (curDeg < 0) curDeg += 360.0

                    var targetSides = Math.round(360.0 / Math.max(12.0, curDeg))
                    var clampedSides = Math.max(3, Math.min(30, targetSides))
                    root.stateRef.polygonSides = clampedSides
                }
            }
            onReleased: {
                root.stateRef.isInteracting = false
                root.stateRef.activeInteractionType = ""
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

    // ── ESTRELLA: Tirador de Proporción Interior (Ratio) ──
    Rectangle {
        id: starRatioHandle
        visible: root.isStarShape
        readonly property int pts: Math.max(3, root.stateRef.starPoints ?? 5)
        readonly property real aValley: -Math.PI / 2.0 + (Math.PI / pts)
        readonly property real sr: Math.max(0.05, Math.min(0.95, root.stateRef.starRatio ?? 0.382))
        x: Math.round(root.gizmoCenterX + (root.gizmoRadiusX * sr) * Math.cos(aValley) - 4)
        y: Math.round(root.gizmoCenterY + (root.gizmoRadiusY * sr) * Math.sin(aValley) - 4)
        width: 8; height: 8; radius: 4
        color: srhMa.pressed ? Theme.warning : Theme.color2
        border.color: "#ffffff"; border.width: 1
        z: 10
        scale: (srhMa.pressed ? 1.5 : (srhHov.hovered ? 1.3 : 1.0)) * root.gizmoScale
        transformOrigin: Item.Center
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 100; easing.type: Easing.OutBack }
        }
        HoverHandler { id: srhHov }
        MouseArea {
            id: srhMa
            anchors.fill: parent; anchors.margins: -6
            cursorShape: Qt.PointingHandCursor; preventStealing: true
            onPressed: {
                root.stateRef.beginTransaction(I18n.t("lockscreen.editor.actions.star_ratio") || "Proporción interior estrella")
                root.stateRef.isInteracting = true
                root.stateRef.activeInteractionType = "star_ratio"
            }
            onPositionChanged: mouse => {
                if (pressed) {
                    var gp = mapToItem(null, mouse.x, mouse.y)
                    var centerGlobal = root.mapToItem(null, root.gizmoCenterX, root.gizmoCenterY)
                    var dx = gp.x - centerGlobal.x
                    var dy = gp.y - centerGlobal.y
                    var rotRad = (root.rotation ?? 0.0) * (Math.PI / 180.0)
                    var localX = dx * Math.cos(rotRad) + dy * Math.sin(rotRad)
                    var localY = -dx * Math.sin(rotRad) + dy * Math.cos(rotRad)

                    var normX = root.gizmoRadiusX > 0 ? (localX / root.gizmoRadiusX) : 0
                    var normY = root.gizmoRadiusY > 0 ? (localY / root.gizmoRadiusY) : 0
                    var distRatio = Math.sqrt(normX * normX + normY * normY)

                    distRatio = Math.max(0.05, Math.min(0.95, distRatio))
                    if (root.stateRef.shiftPressed) {
                        distRatio = Math.round(distRatio * 20.0) / 20.0
                    }
                    root.stateRef.starRatio = Number(distRatio.toFixed(3))
                }
            }
            onReleased: {
                root.stateRef.isInteracting = false
                root.stateRef.activeInteractionType = ""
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

    // ── ESTRELLA: Tirador de Radio de Curvatura de Puntas ──
    Rectangle {
        id: starRadiusHandle
        visible: root.isStarShape
        readonly property real maxR: Math.min(root.gizmoRadiusX, root.gizmoRadiusY) * 0.45
        readonly property real rad: Math.max(0.0, Math.min(maxR, root.stateRef.starRadius ?? 0.0))
        readonly property real crOffset: 14.0 + (maxR > 0 ? (rad / maxR) * (root.gizmoRadiusY * 0.4) : 0.0)
        x: Math.round(root.gizmoCenterX - 4)
        y: Math.round((root.gizmoCenterY - root.gizmoRadiusY) + crOffset - 4)
        width: 8; height: 8; radius: 4
        color: sradhMa.pressed ? Theme.warning : Theme.accent
        border.color: "#ffffff"; border.width: 1
        z: 10
        scale: (sradhMa.pressed ? 1.5 : (sradhHov.hovered ? 1.3 : 1.0)) * root.gizmoScale
        transformOrigin: Item.Center
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 100; easing.type: Easing.OutBack }
        }
        HoverHandler { id: sradhHov }
        MouseArea {
            id: sradhMa
            anchors.fill: parent; anchors.margins: -6
            cursorShape: Qt.PointingHandCursor; preventStealing: true
            property real startX: 0
            property real startY: 0
            property real origRadius: 0
            onPressed: mouse => {
                var gp = root.mapToCanvas(sradhMa, mouse.x, mouse.y)
                startX = gp.x
                startY = gp.y
                origRadius = root.stateRef.starRadius ?? 0.0
                root.stateRef.beginTransaction(I18n.t("lockscreen.editor.actions.star_radius") || "Radio curvatura estrella")
                root.stateRef.isInteracting = true
                root.stateRef.activeInteractionType = "star_radius"
            }
            onPositionChanged: mouse => {
                if (pressed) {
                    var gp = root.mapToCanvas(sradhMa, mouse.x, mouse.y)
                    var rotRad = (root.rotation ?? 0.0) * (Math.PI / 180.0)
                    var gdx = gp.x - startX
                    var gdy = gp.y - startY
                    var ldy = -gdx * Math.sin(rotRad) + gdy * Math.cos(rotRad)

                    var maxAllowed = Math.min(root.curW, root.curH) * 0.35
                    var newR = Math.max(0.0, Math.min(maxAllowed, origRadius + ldy * 0.8))
                    root.stateRef.starRadius = Number(newR.toFixed(1))
                }
            }
            onReleased: {
                root.stateRef.isInteracting = false
                root.stateRef.activeInteractionType = ""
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

    // ── ESTRELLA: Tirador de Cantidad de Puntas (Points / Count) ──
    Rectangle {
        id: starPointsHandle
        visible: root.isStarShape
        readonly property int pts: Math.max(3, root.stateRef.starPoints ?? 5)
        readonly property real a1: -Math.PI / 2.0 + (2.0 * Math.PI / pts)
        x: Math.round(root.gizmoCenterX + root.gizmoRadiusX * Math.cos(a1) - 4)
        y: Math.round(root.gizmoCenterY + root.gizmoRadiusY * Math.sin(a1) - 4)
        width: 8; height: 8; radius: 4
        color: stphMa.pressed ? Theme.warning : Theme.color3
        border.color: "#ffffff"; border.width: 1
        z: 10
        scale: (stphMa.pressed ? 1.5 : (stphHov.hovered ? 1.3 : 1.0)) * root.gizmoScale
        transformOrigin: Item.Center
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 100; easing.type: Easing.OutBack }
        }
        HoverHandler { id: stphHov }
        MouseArea {
            id: stphMa
            anchors.fill: parent; anchors.margins: -6
            cursorShape: Qt.PointingHandCursor; preventStealing: true
            onPressed: {
                root.stateRef.beginTransaction(I18n.t("lockscreen.editor.actions.star_points") || "Cantidad de puntas estrella")
                root.stateRef.isInteracting = true
                root.stateRef.activeInteractionType = "star_points"
            }
            onPositionChanged: mouse => {
                if (pressed) {
                    var gp = mapToItem(null, mouse.x, mouse.y)
                    var centerGlobal = root.mapToItem(null, root.gizmoCenterX, root.gizmoCenterY)
                    var dx = gp.x - centerGlobal.x
                    var dy = gp.y - centerGlobal.y
                    var rotRad = (root.rotation ?? 0.0) * (Math.PI / 180.0)
                    var localX = dx * Math.cos(rotRad) + dy * Math.sin(rotRad)
                    var localY = -dx * Math.sin(rotRad) + dy * Math.cos(rotRad)

                    var curDeg = (Math.atan2(localY, localX) * (180.0 / Math.PI) + 90.0) % 360.0
                    if (curDeg < 0) curDeg += 360.0

                    var targetPoints = Math.round(360.0 / Math.max(12.0, curDeg))
                    var clampedPoints = Math.max(3, Math.min(30, targetPoints))
                    root.stateRef.starPoints = clampedPoints
                }
            }
            onReleased: {
                root.stateRef.isInteracting = false
                root.stateRef.activeInteractionType = ""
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

    // ─────────────────────────────────────────────────────────────────────────
    // 4. MANGO DE ROTACIÓN ("LOLLIPOP HANDLE")
    // ─────────────────────────────────────────────────────────────────────────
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

                onPressed: {
                    root.stateRef.beginTransaction(I18n.t("lockscreen.editor.actions.rotate") || "Rotar elemento")
                    root.stateRef.isInteracting = true
                    root.stateRef.activeInteractionType = "rotate"
                }

                onPositionChanged: mouse => {
                    if (pressed) {
                        var gp = mapToItem(null, mouse.x, mouse.y)
                        var centerGlobal = root.mapToItem(null, root.width / 2, root.height / 2)
                        var dx = gp.x - centerGlobal.x
                        var dy = gp.y - centerGlobal.y
                        // Ángulo en radianes y luego a grados
                        var rad = Math.atan2(dy, dx)
                        var deg = rad * (180.0 / Math.PI) + 90.0 // +90 porque el handle está arriba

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

    // ─────────────────────────────────────────────────────────────────────────
    // 5. TOOLTIP / HUD FLOTANTE DE INFORMACIÓN EN VIVO
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        id: hudAssembly
        visible: root.stateRef && root.stateRef.isInteracting
        anchors.horizontalCenter: parent.horizontalCenter
        y: 0
        scale: root.gizmoScale
        transformOrigin: Item.Top
        z: 100

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: -75
            width: hudRow.implicitWidth + 16
            height: 24
            radius: 12
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.1, 0.90)
            border.color: Theme.accent
            border.width: 1

            Row {
                id: hudRow
                anchors.centerIn: parent
                spacing: 8

                readonly property bool isShapeParamInteraction: [
                    "radius", "circle_sweep", "circle_start", "circle_ratio",
                    "poly_radius", "poly_sides", "star_ratio", "star_radius", "star_points"
                ].indexOf(root.stateRef.activeInteractionType) !== -1

                // Modo Información de Radio Rectángulo
                Text {
                    visible: root.stateRef.activeInteractionType === "radius"
                    text: "Radio: " + (root.stateRef.radiusIndependent
                        ? ("TL: " + Math.round(root.stateRef.radiusTopLeft) + " TR: " + Math.round(root.stateRef.radiusTopRight) + " BR: " + Math.round(root.stateRef.radiusBottomRight) + " BL: " + Math.round(root.stateRef.radiusBottomLeft))
                        : (Math.round(root.stateRef.radiusUniform) + " px"))
                    color: Theme.warning
                    font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                }

                // Modo Círculo: Barrido
                Text {
                    visible: root.stateRef.activeInteractionType === "circle_sweep"
                    text: "Barrido: " + Math.round(root.stateRef.circleSweep) + "°"
                    color: Theme.color1 || Theme.accent
                    font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                }

                // Modo Círculo: Ángulo Inicial
                Text {
                    visible: root.stateRef.activeInteractionType === "circle_start"
                    text: "Ángulo Inicial: " + Math.round(root.stateRef.circleStart) + "°"
                    color: Theme.accent
                    font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                }

                // Modo Círculo: Radio Interior
                Text {
                    visible: root.stateRef.activeInteractionType === "circle_ratio"
                    text: "Radio Interior: " + Math.round(root.stateRef.circleRatio * 100) + "%"
                    color: Theme.color2 || Theme.accent
                    font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                }

                // Modo Polígono: Radio de Esquinas
                Text {
                    visible: root.stateRef.activeInteractionType === "poly_radius"
                    text: "Radio de Esquinas: " + Math.round(root.stateRef.polygonRadius) + " px"
                    color: Theme.warning
                    font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                }

                // Modo Polígono: Cantidad de Lados
                Text {
                    visible: root.stateRef.activeInteractionType === "poly_sides"
                    text: "Cantidad de Lados: " + root.stateRef.polygonSides
                    color: Theme.color3 || Theme.accent
                    font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                }

                // Modo Estrella: Ratio Interior
                Text {
                    visible: root.stateRef.activeInteractionType === "star_ratio"
                    text: "Proporción Interior: " + Math.round(root.stateRef.starRatio * 100) + "%"
                    color: Theme.color2 || Theme.accent
                    font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                }

                // Modo Estrella: Radio de Curvatura
                Text {
                    visible: root.stateRef.activeInteractionType === "star_radius"
                    text: "Radio de Curvatura: " + Math.round(root.stateRef.starRadius) + " px"
                    color: Theme.warning
                    font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                }

                // Modo Estrella: Cantidad de Puntas
                Text {
                    visible: root.stateRef.activeInteractionType === "star_points"
                    text: "Cantidad de Puntas: " + root.stateRef.starPoints
                    color: Theme.color3 || Theme.accent
                    font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                }

                // Modo Información Estándar de Transformación
                Text {
                    visible: !hudRow.isShapeParamInteraction
                    text: "X: " + Math.round(root.stateRef.posX) + "  Y: " + Math.round(root.stateRef.posY)
                    color: Theme.text
                    font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                }
                Text { visible: !hudRow.isShapeParamInteraction; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10 } }
                Text {
                    visible: !hudRow.isShapeParamInteraction
                    text: "W: " + Math.round(root.curW) + " (" + (root.stateRef.scaleX * root.stateRef.uniformScale).toFixed(2) + "x)"
                    color: Theme.accent
                    font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                }
                Text { visible: !hudRow.isShapeParamInteraction; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10 } }
                Text {
                    visible: !hudRow.isShapeParamInteraction
                    text: "H: " + Math.round(root.curH) + " (" + (root.stateRef.scaleY * root.stateRef.uniformScale).toFixed(2) + "x)"
                    color: Theme.accent
                    font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                }
                Text { visible: !hudRow.isShapeParamInteraction; text: "·"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10 } }
                Text {
                    visible: !hudRow.isShapeParamInteraction
                    text: "Rot: " + Math.round(root.stateRef.rotation) + "°"
                    color: Theme.color2 || Theme.accent
                    font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                }
            }
        }
    }
}
