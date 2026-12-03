import QtQuick
import QtQuick.Shapes
import Quickshell.Services.Mpris
import CripertoShell 1.0
import "../LockGeometry.js" as LockGeometry
import "../LockExprAccess.js" as LockExprAccess

Item {
    id: wrapper
    anchors.fill: parent

    property var objectData: null
    property var stateRef: null
    property var wallpaperItem: null
    property string wallpaperPath: ""
    property var sharedWallpaperGlassSource: null
    property var sharedBlurredWallpaperSource: null
    property real screenWidth: 1920
    property real screenHeight: 1080

    property real wallpaperParallaxX: 0
    property real wallpaperParallaxY: 0
    property real wallpaperZoomFactor: 1.0
    property bool parallaxEnabled: true
    property bool isEditMode: false
    readonly property bool isInteractivePreview: wrapper.isEditMode && wrapper.stateRef !== null && (wrapper.stateRef.passwordTestingActive || !wrapper.stateRef.hudVisible)
    readonly property bool isRuntimeInteractive: !wrapper.isEditMode || wrapper.isInteractivePreview
    property var screen: null
    readonly property string screenName: (wrapper.screen && wrapper.screen.name) ? wrapper.screen.name : ""
    readonly property real screenW: wrapper.screenWidth
    readonly property real screenH: wrapper.screenHeight
    readonly property real surfaceW: wrapper.screenWidth
    readonly property real surfaceH: wrapper.screenHeight
    readonly property real aspectRatio: wrapper.screenHeight > 0 ? (wrapper.screenWidth / wrapper.screenHeight) : 1.7778
    readonly property bool isPortrait: wrapper.screenHeight > wrapper.screenWidth
    readonly property bool isFocusedScreen: {
        if (typeof HyprlandEvents !== "undefined" && wrapper.screenName !== "" && HyprlandEvents.focusedMonitor) {
            return HyprlandEvents.focusedMonitor.name === wrapper.screenName
        }
        if (wrapper.stateRef && wrapper.stateRef.activeScreen && wrapper.screen) {
            return wrapper.stateRef.activeScreen === wrapper.screen
        }
        return true
    }

    property real baseContentWidth: effectiveData ? (effectiveData.baseWidth ?? effectiveData.width ?? 100) : 100
    property real baseContentHeight: effectiveData ? (effectiveData.baseHeight ?? effectiveData.height ?? 100) : 100
    property real contentWidth: driverWidth.value
    property real contentHeight: driverHeight.value
    property real unscaledContentWidth: contentWidth
    property real unscaledContentHeight: contentHeight

    property real visualGraphicWidth: contentWidth
    property real visualGraphicHeight: contentHeight
    readonly property alias contentW: wrapper.visualGraphicWidth
    readonly property alias contentH: wrapper.visualGraphicHeight

    property real monitorScaleFactor: 1.0
    property real displayScale: 1.0

    readonly property bool isSelected: wrapper.objectData ? Boolean(wrapper.stateRef && wrapper.stateRef.selectedObjectId === wrapper.objectData.id && wrapper.visible) : false
    readonly property string stableObjId: wrapper.objectData ? String(wrapper.objectData.id || "") : ((wrapper.stateRef && wrapper.stateRef.selectedObjectId) ? String(wrapper.stateRef.selectedObjectId) : "")
    readonly property var effectiveData: (wrapper.isSelected && wrapper.stateRef) ? wrapper.stateRef : (objectData ? objectData : null)

    readonly property var _objectsRef: (wrapper.stateRef && wrapper.stateRef.metaRevision !== undefined) ? wrapper.stateRef.metaRevision : ((wrapper.stateRef && wrapper.stateRef.objects) ? wrapper.stateRef.objects : [])
    readonly property var parentGroup: {
        var _ = _objectsRef
        if (!effectiveData || !effectiveData.groupId || !wrapper.stateRef) return null
        return wrapper.stateRef.getObjectById(effectiveData.groupId)
    }

    readonly property string scopeId: {
        var _ = _objectsRef
        if (!effectiveData || !wrapper.stateRef) return "@"
        if (effectiveData.type === "group" && effectiveData.state && Object.keys(effectiveData.state).length > 0) {
            return wrapper.stableObjId || "@"
        }
        var curGid = effectiveData.groupId
        var hops = 0
        while (curGid && hops++ < 64) {
            var grp = wrapper.stateRef.getObjectById(curGid)
            if (!grp) break
            if (grp.state && Object.keys(grp.state).length > 0) {
                return grp.id
            }
            curGid = grp.groupId
        }
        return "@"
    }

    readonly property bool isParentGroupSelected: wrapper.stateRef && effectiveData && wrapper.stateRef.selectedObjectId === effectiveData.groupId

    function _ancestorFlag(propName) {
        if (!parentGroup || !wrapper.stateRef) return false
        var cur = parentGroup
        var hops = 0
        while (cur && hops++ < 64) {
            var isCurSel = wrapper.stateRef.selectedObjectId === cur.id
            var val = isCurSel ? (wrapper.stateRef[propName] ?? false) : (cur[propName] ?? false)
            if (val) return true
            if (!cur.groupId) break
            cur = wrapper.stateRef.getObjectById(cur.groupId)
        }
        return false
    }

    function _ancestorSum(propName) {
        if (!parentGroup || !wrapper.stateRef) return 0.0
        var sum = 0.0
        var cur = parentGroup
        var hops = 0
        while (cur && hops++ < 64) {
            var isCurSel = wrapper.stateRef.selectedObjectId === cur.id
            sum += Number(isCurSel ? (wrapper.stateRef[propName] ?? 0.0) : (cur[propName] ?? 0.0)) || 0.0
            if (!cur.groupId) break
            cur = wrapper.stateRef.getObjectById(cur.groupId)
        }
        return sum
    }

    // Bloqueo de Posición (heredado del grupo si aplica)
    readonly property bool isParentGroupLocked: _ancestorFlag("locked")
    readonly property bool isEffectivelyLocked: (effectiveData ? (effectiveData.locked ?? false) : false) || isParentGroupLocked

    // Posicionamiento & Escalado Responsivo (heredado del grupo si aplica)
    readonly property string positionMode: effectiveData ? (effectiveData.positionMode ?? "ratio") : "ratio"
    readonly property real anchorX: effectiveData ? (effectiveData.anchorX ?? 0.5) : 0.5
    readonly property real anchorY: effectiveData ? (effectiveData.anchorY ?? 0.5) : 0.5
    readonly property real anchorOffsetX: effectiveData ? (effectiveData.anchorOffsetX ?? 0.0) : 0.0
    readonly property real anchorOffsetY: effectiveData ? (effectiveData.anchorOffsetY ?? 0.0) : 0.0
    readonly property string scaleMode: {
        if (parentGroup && wrapper.stateRef) {
            var cur = parentGroup
            var hops = 0
            while (cur && cur.groupId && hops++ < 64) {
                var p = wrapper.stateRef.getObjectById(cur.groupId)
                if (!p) break
                cur = p
            }
            var isRootSel = wrapper.stateRef.selectedObjectId === cur.id
            return isRootSel ? (wrapper.stateRef.scaleMode ?? "fitMin") : (cur.scaleMode ?? "fitMin")
        }
        return effectiveData ? (effectiveData.scaleMode ?? "fitMin") : "fitMin"
    }
    readonly property bool responsiveScale: {
        if (parentGroup && wrapper.stateRef) {
            var cur = parentGroup
            var hops = 0
            while (cur && cur.groupId && hops++ < 64) {
                var p = wrapper.stateRef.getObjectById(cur.groupId)
                if (!p) break
                cur = p
            }
            var isRootSel = wrapper.stateRef.selectedObjectId === cur.id
            return isRootSel ? (wrapper.stateRef.responsiveScale ?? true) : (cur.responsiveScale ?? true)
        }
        return effectiveData ? (effectiveData.responsiveScale ?? true) : true
    }
    readonly property real effectiveMonitorScale: LockGeometry.getEffectiveMonitorScale(effectiveData, parentGroup, wrapper.screenWidth, wrapper.screenHeight, wrapper.stateRef, wrapper.displayScale)

    // Parallax & Zoom radial alrededor del centro (heredado del grupo si aplica)
    readonly property bool isParentGroupParallax: _ancestorFlag("parallaxFollow")
    readonly property real parentGroupParallaxFactor: isParentGroupSelected ? (wrapper.stateRef.parallaxFactor ?? 1.0) : (parentGroup ? (parentGroup.parallaxFactor ?? 1.0) : 1.0)
    readonly property bool parallaxFollow: isParentGroupParallax || (effectiveData ? (effectiveData.parallaxFollow ?? false) : false)
    readonly property real baseParallaxFactor: isParentGroupParallax ? parentGroupParallaxFactor : (effectiveData ? (effectiveData.parallaxFactor ?? 1.0) : 1.0)
    readonly property real parallaxFactor: wrapper.getExpr("parallaxFactor") !== "" ? driverParallaxFactor.value : wrapper.baseParallaxFactor
    readonly property bool isParallaxActive: parallaxFollow && wrapper.parallaxEnabled && (!wrapper.stateRef || !wrapper.stateRef.isInteracting)
    readonly property real targetParallaxScale: isParallaxActive ? (1.0 + (wrapper.wallpaperZoomFactor - 1.0) * wrapper.parallaxFactor) : 1.0
    property real effectiveParallaxScale: 1.0
    Binding { target: wrapper; property: "effectiveParallaxScale"; value: wrapper.targetParallaxScale }
    Behavior on effectiveParallaxScale {
        enabled: !wrapper.isParallaxActive && LockEnv.animationsAllowed
        NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
    }

    readonly property bool isPositionAnimating: {
        if (driverPosX && driverPosX.isAnimating) return true
        if (driverPosY && driverPosY.isAnimating) return true
        if (driverGroupOffsetX && driverGroupOffsetX.isAnimating) return true
        if (driverGroupOffsetY && driverGroupOffsetY.isAnimating) return true
        return false
    }

    function getGroupWorldPos(grp) {
        return LockGeometry.getGroupWorldPos(grp, wrapper.screenWidth, wrapper.screenHeight, wrapper.stateRef, wrapper.isPositionAnimating, wrapper.displayScale)
    }

    readonly property var parentGroupWorldPos: getGroupWorldPos(parentGroup)
    readonly property real groupRatioX: isParentGroupSelected ? wrapper.stateRef.posX_ratio : (parentGroup ? (parentGroup.posX_ratio ?? 0.5) : 0.5)
    readonly property real groupRatioY: isParentGroupSelected ? wrapper.stateRef.posY_ratio : (parentGroup ? (parentGroup.posY_ratio ?? 0.5) : 0.5)

    readonly property real parentGroupScaleX: isParentGroupSelected ? (wrapper.stateRef.scaleX ?? 1.0) : (parentGroup ? (parentGroup.scaleX ?? 1.0) : 1.0)
    readonly property real parentGroupScaleY: isParentGroupSelected ? (wrapper.stateRef.scaleY ?? 1.0) : (parentGroup ? (parentGroup.scaleY ?? 1.0) : 1.0)
    readonly property real parentGroupUniformScale: isParentGroupSelected ? (wrapper.stateRef.uniformScale ?? 1.0) : (parentGroup ? (parentGroup.uniformScale ?? 1.0) : 1.0)
    readonly property real parentGroupRotation: parentGroup ? parentGroupWorldPos.rot : 0.0
    readonly property real parentGroupPerspX: _ancestorSum("perspectiveX")
    readonly property real parentGroupPerspY: _ancestorSum("perspectiveY")
    readonly property real parentGroupPerspDist: isParentGroupSelected ? (wrapper.stateRef.perspectiveDistance ?? 800.0) : (parentGroup ? (parentGroup.perspectiveDistance ?? 800.0) : 800.0)
    readonly property real effGroupScaleX: parentGroup ? parentGroupWorldPos.scaleX : 1.0
    readonly property real effGroupScaleY: parentGroup ? parentGroupWorldPos.scaleY : 1.0

    readonly property real effGroupOffsetX: (wrapper.getExpr("groupOffsetX") !== "" || (parentGroup && wrapper.getExpr("posX") !== "")) ? driverGroupOffsetX.value : (effectiveData ? (effectiveData.groupOffsetX ?? 0) : 0)
    readonly property real effGroupOffsetY: (wrapper.getExpr("groupOffsetY") !== "" || (parentGroup && wrapper.getExpr("posY") !== "")) ? driverGroupOffsetY.value : (effectiveData ? (effectiveData.groupOffsetY ?? 0) : 0)

    readonly property real basePosX: {
        if (parentGroup) {
            var grpPos = parentGroupWorldPos
            var mScale = (grpPos.monScale !== undefined) ? grpPos.monScale : wrapper.effectiveMonitorScale
            var unrotX = effGroupOffsetX * grpPos.scaleX * mScale
            var unrotY = effGroupOffsetY * grpPos.scaleY * mScale
            var rad = grpPos.rot * (Math.PI / 180.0)
            var rotX = unrotX * Math.cos(rad) - unrotY * Math.sin(rad)
            var finalRotX = isPositionAnimating ? rotX : Math.round(rotX)
            return grpPos.x + finalRotX
        }
        if (wrapper.positionMode === "anchor") {
            var rawAx = wrapper.anchorX * wrapper.screenWidth + wrapper.anchorOffsetX * wrapper.effectiveMonitorScale
            return isPositionAnimating ? rawAx : Math.round(rawAx)
        }
        var rawX = effectiveData ? ((effectiveData.posX_ratio ?? 0.5) * wrapper.screenWidth) : (wrapper.screenWidth / 2)
        return isPositionAnimating ? rawX : Math.round(rawX)
    }
    readonly property real basePosY: {
        if (parentGroup) {
            var grpPos = parentGroupWorldPos
            var mScale = (grpPos.monScale !== undefined) ? grpPos.monScale : wrapper.effectiveMonitorScale
            var unrotX = effGroupOffsetX * grpPos.scaleX * mScale
            var unrotY = effGroupOffsetY * grpPos.scaleY * mScale
            var rad = grpPos.rot * (Math.PI / 180.0)
            var rotY = unrotX * Math.sin(rad) + unrotY * Math.cos(rad)
            var finalRotY = isPositionAnimating ? rotY : Math.round(rotY)
            return grpPos.y + finalRotY
        }
        if (wrapper.positionMode === "anchor") {
            var rawAy = wrapper.anchorY * wrapper.screenHeight + wrapper.anchorOffsetY * wrapper.effectiveMonitorScale
            return isPositionAnimating ? rawAy : Math.round(rawAy)
        }
        var rawY = effectiveData ? ((effectiveData.posY_ratio ?? 0.38) * wrapper.screenHeight) : (wrapper.screenHeight * 0.38)
        return isPositionAnimating ? rawY : Math.round(rawY)
    }

    readonly property real zoomOffsetX: (basePosX - wrapper.screenWidth / 2) * (wrapper.wallpaperZoomFactor - 1.0)
    readonly property real zoomOffsetY: (basePosY - wrapper.screenHeight / 2) * (wrapper.wallpaperZoomFactor - 1.0)

    readonly property real targetParallaxX: isParallaxActive ? ((wallpaperParallaxX + zoomOffsetX) * parallaxFactor) : 0
    readonly property real targetParallaxY: isParallaxActive ? ((wallpaperParallaxY + zoomOffsetY) * parallaxFactor) : 0

    property real effectiveParallaxX: 0
    property real effectiveParallaxY: 0
    Binding { target: wrapper; property: "effectiveParallaxX"; value: wrapper.targetParallaxX }
    Binding { target: wrapper; property: "effectiveParallaxY"; value: wrapper.targetParallaxY }
    Behavior on effectiveParallaxX {
        enabled: !wrapper.isParallaxActive && LockEnv.animationsAllowed
        NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
    }
    Behavior on effectiveParallaxY {
        enabled: !wrapper.isParallaxActive && LockEnv.animationsAllowed
        NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
    }

    // Expresiones Dinámicas (LockExpressionEngine)
    readonly property var objExpressions: effectiveData ? (effectiveData.expressions || null) : null
    function getExpr(key) {
        return LockExprAccess.getExpr(key, wrapper.effectiveData || wrapper.objectData, wrapper.stateRef, wrapper.isSelected)
    }
    readonly property bool hasDynamicPosExpr: parentGroup
        ? (getExpr("groupOffsetX") !== "" || getExpr("groupOffsetY") !== "" || getExpr("posX") !== "" || getExpr("posY") !== "")
        : (getExpr("posX") !== "" || getExpr("posY") !== "")

    readonly property var objMotion: effectiveData ? (effectiveData.motion || null) : null
    function getMotion(key) {
        return LockExprAccess.getMotion(key, wrapper.effectiveData || wrapper.objectData, wrapper.stateRef, wrapper.isSelected)
    }

    property bool isInteractivelyHovered: false
    property bool isInteractivelyPressed: false
    readonly property bool isWidgetHovered: widgetHoverHandler.hovered || (editOverlayLoader.item ? editOverlayLoader.item.touchHovered : false) || (actionMouseArea.enabled && actionMouseArea.containsMouse) || isInteractivelyHovered
    readonly property bool isWidgetPressed: (editOverlayLoader.item ? editOverlayLoader.item.touchPressed : false) || (actionMouseArea.enabled && actionMouseArea.pressed) || isInteractivelyPressed
    onIsWidgetHoveredChanged: {
        if (visible && (_regId !== "" || _regAlias !== "") && typeof LockElementRegistry !== "undefined") {
            LockElementRegistry.interactionRevision++
        }
    }
    onIsWidgetPressedChanged: {
        if (visible && (_regId !== "" || _regAlias !== "") && typeof LockElementRegistry !== "undefined") {
            LockElementRegistry.interactionRevision++
        }
    }

    LockPropertyDriver {
        id: driverScaleX
        propName: "scaleX"
        baseValue: effectiveData ? (effectiveData.scaleX ?? 1.0) : 1.0
        expression: wrapper.getExpr("scaleX")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }

    LockPropertyDriver {
        id: driverScaleY
        propName: "scaleY"
        baseValue: effectiveData ? (effectiveData.scaleY ?? 1.0) : 1.0
        expression: wrapper.getExpr("scaleY")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }

    LockPropertyDriver {
        id: driverUniformScale
        propName: "uniformScale"
        baseValue: effectiveData ? (effectiveData.uniformScale ?? 1.0) : 1.0
        expression: wrapper.getExpr("uniformScale")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }

    LockPropertyDriver {
        id: driverRotation
        propName: "rotation"
        baseValue: effectiveData ? (effectiveData.rotation ?? 0.0) : 0.0
        expression: wrapper.getExpr("rotation")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }

    LockPropertyDriver {
        id: driverOpacity
        propName: "elementOpacity"
        baseValue: effectiveData ? (effectiveData.elementOpacity ?? 1.0) : 1.0
        expression: wrapper.getExpr("elementOpacity")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }

    LockPropertyDriver {
        id: driverGroupOffsetX
        propName: "groupOffsetX"
        baseValue: effectiveData ? (effectiveData.groupOffsetX ?? 0) : 0
        expression: wrapper.getExpr("groupOffsetX") || (parentGroup ? wrapper.getExpr("posX") : "")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }

    LockPropertyDriver {
        id: driverGroupOffsetY
        propName: "groupOffsetY"
        baseValue: effectiveData ? (effectiveData.groupOffsetY ?? 0) : 0
        expression: wrapper.getExpr("groupOffsetY") || (parentGroup ? wrapper.getExpr("posY") : "")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }

    LockPropertyDriver {
        id: driverPosX
        propName: "posX"
        baseValue: basePosX
        expression: parentGroup ? "" : wrapper.getExpr("posX")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }

    LockPropertyDriver {
        id: driverPosY
        propName: "posY"
        baseValue: basePosY
        expression: parentGroup ? "" : wrapper.getExpr("posY")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }

    LockPropertyDriver {
        id: driverPerspX
        propName: "perspectiveX"
        baseValue: effectiveData ? (effectiveData.perspectiveX ?? 0.0) : 0.0
        expression: wrapper.getExpr("perspectiveX")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }

    LockPropertyDriver {
        id: driverPerspY
        propName: "perspectiveY"
        baseValue: effectiveData ? (effectiveData.perspectiveY ?? 0.0) : 0.0
        expression: wrapper.getExpr("perspectiveY")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }

    LockPropertyDriver {
        id: driverPerspDist
        propName: "perspectiveDistance"
        baseValue: parentGroup ? parentGroupPerspDist : (effectiveData ? (effectiveData.perspectiveDistance ?? 800.0) : 800.0)
        expression: wrapper.getExpr("perspectiveDistance")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }

    LockPropertyDriver {
        id: driverParallaxFactor
        propName: "parallaxFactor"
        baseValue: wrapper.baseParallaxFactor
        expression: wrapper.getExpr("parallaxFactor")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }

    LockPropertyDriver {
        id: driverWidth
        propName: "width"
        baseValue: wrapper.baseContentWidth
        expression: wrapper.getExpr("width") || wrapper.getExpr("baseWidth")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }

    LockPropertyDriver {
        id: driverHeight
        propName: "height"
        baseValue: wrapper.baseContentHeight
        expression: wrapper.getExpr("height") || wrapper.getExpr("baseHeight")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }

    LockPropertyDriver {
        id: driverPivotX
        propName: "pivotX"
        baseValue: effectiveData ? (effectiveData.pivotX ?? 0.5) : 0.5
        expression: wrapper.getExpr("pivotX")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }

    LockPropertyDriver {
        id: driverPivotY
        propName: "pivotY"
        baseValue: effectiveData ? (effectiveData.pivotY ?? 0.5) : 0.5
        expression: wrapper.getExpr("pivotY")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }

    // Desenfoque (Frosted Glass)
    readonly property bool _allowBlur: true
    readonly property bool objBlurEnabled: wrapper._allowBlur && (!effectiveData ? false : (effectiveData.blurEnabled ?? false)) && !objLiquidGlassEnabled
    readonly property real baseBlurAmount: effectiveData ? (effectiveData.blurAmount ?? 0.85) : 0.85
    readonly property real baseBlurMax: effectiveData ? (effectiveData.blurMax ?? 48.0) : 48.0
    readonly property real baseGlassTintOpacity: effectiveData ? (effectiveData.glassTintOpacity ?? 0.35) : 0.35

    LockPropertyDriver {
        id: driverBlurAmount
        propName: "blurAmount"
        baseValue: wrapper.baseBlurAmount
        expression: wrapper.getExpr("blurAmount")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }
    LockPropertyDriver {
        id: driverBlurMax
        propName: "blurMax"
        baseValue: wrapper.baseBlurMax
        expression: wrapper.getExpr("blurMax")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }
    LockPropertyDriver {
        id: driverGlassTintOpacity
        propName: "glassTintOpacity"
        baseValue: wrapper.baseGlassTintOpacity
        expression: wrapper.getExpr("glassTintOpacity")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }
    readonly property real objBlurAmount: {
        var ba = driverBlurAmount.value
        return ba > 1.0 ? Math.max(0.0, Math.min(1.0, ba / 100.0)) : Math.max(0.0, Math.min(1.0, ba))
    }
    readonly property real objBlurMax: Math.max(1.0, driverBlurMax.value)
    readonly property real objGlassTintOpacity: Math.max(0.0, Math.min(1.0, driverGlassTintOpacity.value))

    // Vidrio Líquido (Liquid Glass)
    readonly property bool objLiquidGlassEnabled: effectiveData ? (effectiveData.liquidGlassEnabled ?? false) : false
    readonly property real baseLiquidBezel: effectiveData ? (effectiveData.liquidBezel ?? 18.0) : 18.0
    readonly property real baseLiquidThickness: effectiveData ? (effectiveData.liquidThickness ?? 24.0) : 24.0
    readonly property real baseLiquidIor: effectiveData ? (effectiveData.liquidIor ?? 1.5) : 1.5
    readonly property real baseLiquidDispersion: effectiveData ? (effectiveData.liquidDispersion ?? 0.06) : 0.06
    readonly property real baseLiquidFrost: effectiveData ? (effectiveData.liquidFrost ?? 1.5) : 1.5
    readonly property real baseLiquidSaturation: effectiveData ? (effectiveData.liquidSaturation ?? 1.25) : 1.25
    readonly property real baseLiquidRim: effectiveData ? (effectiveData.liquidRim ?? 0.75) : 0.75
    readonly property real baseLiquidLightAngle: effectiveData ? (effectiveData.liquidLightAngle ?? 315.0) : 315.0
    readonly property real baseLiquidTintAmount: effectiveData ? (effectiveData.liquidTintAmount ?? 0.12) : 0.12

    LockPropertyDriver {
        id: driverLiquidBezel
        propName: "liquidBezel"
        baseValue: wrapper.baseLiquidBezel
        expression: wrapper.getExpr("liquidBezel")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }
    LockPropertyDriver {
        id: driverLiquidThickness
        propName: "liquidThickness"
        baseValue: wrapper.baseLiquidThickness
        expression: wrapper.getExpr("liquidThickness")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }
    LockPropertyDriver {
        id: driverLiquidIor
        propName: "liquidIor"
        baseValue: wrapper.baseLiquidIor
        expression: wrapper.getExpr("liquidIor")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }
    LockPropertyDriver {
        id: driverLiquidDispersion
        propName: "liquidDispersion"
        baseValue: wrapper.baseLiquidDispersion
        expression: wrapper.getExpr("liquidDispersion")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }
    LockPropertyDriver {
        id: driverLiquidFrost
        propName: "liquidFrost"
        baseValue: wrapper.baseLiquidFrost
        expression: wrapper.getExpr("liquidFrost")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }
    LockPropertyDriver {
        id: driverLiquidSaturation
        propName: "liquidSaturation"
        baseValue: wrapper.baseLiquidSaturation
        expression: wrapper.getExpr("liquidSaturation")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }
    LockPropertyDriver {
        id: driverLiquidRim
        propName: "liquidRim"
        baseValue: wrapper.baseLiquidRim
        expression: wrapper.getExpr("liquidRim")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }
    LockPropertyDriver {
        id: driverLiquidLightAngle
        propName: "liquidLightAngle"
        baseValue: wrapper.baseLiquidLightAngle
        expression: wrapper.getExpr("liquidLightAngle")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }
    LockPropertyDriver {
        id: driverLiquidTintAmount
        propName: "liquidTintAmount"
        baseValue: wrapper.baseLiquidTintAmount
        expression: wrapper.getExpr("liquidTintAmount")
        player: wrapper.player
        scopeId: wrapper.scopeId
        objId: wrapper.stableObjId
        isHovered: wrapper.isWidgetHovered
        isPressed: wrapper.isWidgetPressed
    }

    readonly property real objLiquidBezel: Math.max(1.0, driverLiquidBezel.value)
    readonly property real objLiquidThickness: driverLiquidThickness.value
    readonly property real objLiquidIor: Math.max(1.0, driverLiquidIor.value)
    readonly property real objLiquidDispersion: Math.max(0.0, driverLiquidDispersion.value)
    readonly property real objLiquidFrost: Math.max(0.0, driverLiquidFrost.value)
    readonly property real objLiquidSaturation: Math.max(0.0, driverLiquidSaturation.value)
    readonly property real objLiquidRim: Math.max(0.0, driverLiquidRim.value)
    readonly property real objLiquidLightAngle: driverLiquidLightAngle.value
    readonly property real objLiquidTintAmount: Math.max(0.0, Math.min(1.0, driverLiquidTintAmount.value))

    readonly property alias driverWidth: driverWidth
    readonly property alias driverHeight: driverHeight
    readonly property alias driverPivotX: driverPivotX
    readonly property alias driverPivotY: driverPivotY
    readonly property bool isPivotAnimating: (driverPivotX && driverPivotX.isAnimating) || (driverPivotY && driverPivotY.isAnimating)
    readonly property bool isSizeAnimating: (driverWidth && driverWidth.isAnimating) || (driverHeight && driverHeight.isAnimating)
    readonly property bool isAnyTransformAnimating: isPositionAnimating || isSizeAnimating || isPivotAnimating || (driverUniformScale && driverUniformScale.isAnimating) || (driverScaleX && driverScaleX.isAnimating) || (driverScaleY && driverScaleY.isAnimating) || (driverRotation && driverRotation.isAnimating)

    readonly property real objPivotX: driverPivotX.value
    readonly property real objPivotY: driverPivotY.value

    readonly property real visualWidth: wrapper.contentWidth
    readonly property real visualHeight: wrapper.contentHeight

    readonly property real anchorPosX: driverPosX.value + effectiveParallaxX
    readonly property real anchorPosY: driverPosY.value + effectiveParallaxY

    readonly property var _visualCenterPos: (Math.abs(objPivotX - 0.5) < 0.0001 && Math.abs(objPivotY - 0.5) < 0.0001)
        ? ({ x: anchorPosX, y: anchorPosY })
        : LockGeometry.anchorToVisualCenter(
            anchorPosX, anchorPosY,
            objPivotX, objPivotY,
            visualWidth, visualHeight,
            objRotation
        )

    readonly property real objPosX: _visualCenterPos.x
    readonly property real objPosY: _visualCenterPos.y

    readonly property real objScaleX: driverScaleX.value * effGroupScaleX
    readonly property real objScaleY: driverScaleY.value * effGroupScaleY
    readonly property real objUniformScale: driverUniformScale.value
    readonly property real objRotation: driverRotation.value + (parentGroup ? parentGroupRotation : 0.0)
    readonly property real objPerspX: driverPerspX.value + (parentGroup ? parentGroupPerspX : 0.0)
    readonly property real objPerspY: driverPerspY.value + (parentGroup ? parentGroupPerspY : 0.0)
    readonly property real objPerspDist: Math.max(10.0, driverPerspDist.value)

    // MPRIS & Reproductor Multimedia de Contexto
    property var playerOverride: undefined
    readonly property var player: playerOverride !== undefined ? playerOverride : LockEnv.player
    readonly property bool hasPlayer: Boolean(player)
    readonly property bool isAudioPlaying: hasPlayer && (player.playbackState === 1 || (typeof MprisPlaybackState !== "undefined" && player.playbackState === MprisPlaybackState.Playing))
    readonly property bool hasMedia: hasPlayer && Boolean(player.trackTitle)
    readonly property bool hasCover: hasPlayer && Boolean(player.trackArtUrl)

    // Condición de Visibilidad Universal con Transición Suave de 150ms
    readonly property string visibleCondition: {
        if (wrapper.isSelected && wrapper.stateRef && wrapper.stateRef.visibleCondition !== undefined && wrapper.stateRef.visibleCondition !== "") {
            return wrapper.stateRef.visibleCondition
        }
        if (effectiveData && effectiveData.visibleCondition !== undefined && effectiveData.visibleCondition !== "") {
            return effectiveData.visibleCondition
        }
        if (effectiveData && effectiveData.hideWhenNoMedia) {
            return effectiveData.hideWhenNoCover ? "hasMedia && hasCover" : "hasMedia"
        }
        if (effectiveData && effectiveData.hideWhenNoCover) {
            return "hasCover"
        }
        return ""
    }

    readonly property bool _condUsesTyping: Boolean(visibleCondition && (visibleCondition.indexOf("passwordLength") !== -1 || visibleCondition.indexOf("isTypingPassword") !== -1 || visibleCondition.indexOf("authState") !== -1))
    readonly property bool _condUsesSecond: Boolean(visibleCondition && (visibleCondition.indexOf("second") !== -1 || visibleCondition.indexOf("Second") !== -1 || visibleCondition.indexOf("dayProgress") !== -1))
    readonly property bool conditionSatisfied: {
        if (!visibleCondition || visibleCondition.trim() === "") return true
        var _e = (typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.contextRevision : 0
        var _t = (_condUsesTyping && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.typingRevision : 0
        var _s = (_condUsesSecond && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.secondRevision : 0
        return LockExpressionEngine.evalCondition(visibleCondition, wrapper)
    }

    readonly property real fadeInMs: (effectiveData && effectiveData.fadeInMs !== undefined) ? Math.max(0, Number(effectiveData.fadeInMs)) : 150
    readonly property real fadeOutMs: (effectiveData && effectiveData.fadeOutMs !== undefined) ? Math.max(0, Number(effectiveData.fadeOutMs)) : 150
    readonly property real fadeDelayMs: (effectiveData && effectiveData.fadeDelayMs !== undefined) ? Math.max(0, Number(effectiveData.fadeDelayMs)) : 0

    readonly property real conditionTargetOpacity: conditionSatisfied ? 1.0 : 0.0
    property real effectiveTargetOpacity: 0.0

    Timer {
        id: fadeDelayTimer
        repeat: false
        onTriggered: {
            wrapper.effectiveTargetOpacity = 1.0
        }
    }

    onConditionSatisfiedChanged: {
        if (conditionSatisfied) {
            if (fadeDelayMs > 0 && LockEnv.animationsAllowed) {
                effectiveTargetOpacity = 0.0
                fadeDelayTimer.interval = fadeDelayMs
                fadeDelayTimer.restart()
            } else {
                fadeDelayTimer.stop()
                effectiveTargetOpacity = 1.0
            }
        } else {
            fadeDelayTimer.stop()
            effectiveTargetOpacity = 0.0
        }
    }

    property real conditionAnimatedOpacity: effectiveTargetOpacity
    Binding {
        target: wrapper
        property: "conditionAnimatedOpacity"
        value: wrapper.effectiveTargetOpacity
    }
    Behavior on conditionAnimatedOpacity {
        enabled: LockEnv.animationsAllowed
        NumberAnimation {
            duration: wrapper.effectiveTargetOpacity >= 1.0 ? wrapper.fadeInMs : wrapper.fadeOutMs
            easing.type: Easing.InOutQuad
        }
    }

    readonly property bool baseVisible: (effectiveData ? (effectiveData.visible !== false) : true)
    readonly property bool conditionVisible: conditionSatisfied || (conditionAnimatedOpacity > 0.001 && LockEnv.animationsAllowed)
    visible: wrapper.isEditMode || (baseVisible && conditionVisible)

    readonly property real rawObjOpacity: driverOpacity.value
    readonly property real baseCalculatedOpacity: rawObjOpacity > 1.0 ? Math.min(1.0, Math.max(0.0, rawObjOpacity / 100.0)) : Math.min(1.0, Math.max(0.0, rawObjOpacity))
    readonly property real objOpacity: baseCalculatedOpacity * ((wrapper.isEditMode && !wrapper.isInteractivePreview) ? (conditionSatisfied ? 1.0 : 0.35) : conditionAnimatedOpacity)

    function syncDimensionsToState() {
        if (wrapper.isSelected && wrapper.visible && wrapper.stateRef) {
            if ("activeContentWidth" in wrapper.stateRef && wrapper.stateRef.activeContentWidth !== wrapper.unscaledContentWidth) {
                wrapper.stateRef.activeContentWidth = wrapper.unscaledContentWidth
            }
            if ("activeContentHeight" in wrapper.stateRef && wrapper.stateRef.activeContentHeight !== wrapper.unscaledContentHeight) {
                wrapper.stateRef.activeContentHeight = wrapper.unscaledContentHeight
            }
        }
    }

    function queueSyncDimensions() {
        Qt.callLater(wrapper.syncDimensionsToState)
    }

    onUnscaledContentWidthChanged: queueSyncDimensions()
    onUnscaledContentHeightChanged: queueSyncDimensions()
    onIsSelectedChanged: queueSyncDimensions()
    onVisibleChanged: queueSyncDimensions()
    property string _regId: ""
    property string _regAlias: ""
    property string _regScreen: ""

    onScreenNameChanged: _reregisterElement()
    onObjectDataChanged: _reregisterElement()
    onStableObjIdChanged: _reregisterElement()
    onEffectiveDataChanged: _reregisterElement()

    function _reregisterElement() {
        if (typeof LockElementRegistry === "undefined") return
        var nid = wrapper.stableObjId
        var nalias = (effectiveData && effectiveData.alias) ? String(effectiveData.alias) : ""
        var nscr = wrapper.screenName
        if (_regId === nid && _regAlias === nalias && _regScreen === nscr) return
        if (_regId !== "" || _regAlias !== "") {
            LockElementRegistry.unregister(_regId, _regAlias, wrapper, _regScreen)
        }
        _regId = nid
        _regAlias = nalias
        _regScreen = nscr
        if (nid !== "" || nalias !== "") {
            LockElementRegistry.register(nid, nalias, wrapper, nscr)
        }
    }

    Component.onCompleted: {
        effectiveTargetOpacity = conditionTargetOpacity
        queueSyncDimensions()
        _reregisterElement()
        Qt.callLater(wrapper._reregisterElement)
    }

    Component.onDestruction: {
        if (typeof LockElementRegistry !== "undefined" && (_regId !== "" || _regAlias !== "")) {
            LockElementRegistry.unregister(_regId, _regAlias, wrapper, _regScreen)
        }
    }

    function getEffectiveProp(pName) {
        if (pName === "width") return contentWidth
        if (pName === "height") return contentHeight
        if (pName === "contentWidth") return contentWidth
        if (pName === "contentHeight") return contentHeight
        if (pName === "x") return driverPosX ? driverPosX.value : 0
        if (pName === "y") return driverPosY ? driverPosY.value : 0
        if (pName === "scaleX") return driverScaleX ? driverScaleX.value : 1.0
        if (pName === "scaleY") return driverScaleY ? driverScaleY.value : 1.0
        if (pName === "scale" || pName === "uniformScale") return driverUniformScale ? driverUniformScale.value : 1.0
        if (pName === "pivotX") return driverPivotX ? driverPivotX.value : 0.5
        if (pName === "pivotY") return driverPivotY ? driverPivotY.value : 0.5
        if (pName === "rotation") return driverRotation ? driverRotation.value : 0
        if (pName === "opacity" || pName === "elementOpacity") return driverOpacity ? driverOpacity.value : 1.0
        if (pName === "groupOffsetX") return driverGroupOffsetX ? driverGroupOffsetX.value : 0
        if (pName === "groupOffsetY") return driverGroupOffsetY ? driverGroupOffsetY.value : 0
        if (pName === "blurAmount") return driverBlurAmount ? driverBlurAmount.value : 0.85
        if (pName === "blurMax") return driverBlurMax ? driverBlurMax.value : 48.0
        if (pName === "glassTintOpacity") return driverGlassTintOpacity ? driverGlassTintOpacity.value : 0.35
        if (pName === "liquidBezel") return driverLiquidBezel ? driverLiquidBezel.value : 18.0
        if (pName === "liquidThickness") return driverLiquidThickness ? driverLiquidThickness.value : 24.0
        if (pName === "liquidIor") return driverLiquidIor ? driverLiquidIor.value : 1.5
        if (pName === "liquidDispersion") return driverLiquidDispersion ? driverLiquidDispersion.value : 0.06
        if (pName === "liquidFrost") return driverLiquidFrost ? driverLiquidFrost.value : 1.5
        if (pName === "liquidSaturation") return driverLiquidSaturation ? driverLiquidSaturation.value : 1.25
        if (pName === "liquidRim") return driverLiquidRim ? driverLiquidRim.value : 0.75
        if (pName === "liquidLightAngle") return driverLiquidLightAngle ? driverLiquidLightAngle.value : 315.0
        if (pName === "liquidTintAmount") return driverLiquidTintAmount ? driverLiquidTintAmount.value : 0.12
        if (pName === "isHovered") return wrapper.isWidgetHovered ? 1 : 0
        if (pName === "isPressed") return wrapper.isWidgetPressed ? 1 : 0
        return 0
    }

    // HITBOX & ACCIONES (Fase 3)
    readonly property var hitboxData: (effectiveData && effectiveData.hitbox && typeof effectiveData.hitbox === "object" && Object.keys(effectiveData.hitbox).length > 0) ? effectiveData.hitbox : null
    readonly property var actionsData: effectiveData ? effectiveData.actions : null
    readonly property bool hasActions: {
        if (!actionsData || typeof actionsData !== "object") return false
        for (var k in actionsData) {
            if (actionsData[k] && typeof actionsData[k] === "string" && actionsData[k].trim() !== "") return true
        }
        return false
    }

    readonly property bool hasInteractiveExpr: {
        var ex = effectiveData ? effectiveData.expressions : null
        if (!ex || typeof ex !== "object") return false
        for (var k in ex) {
            var v = ex[k]
            if (typeof v === "string" && /\b(?:hover|press|toggle|cycle|steptoggle)\s*\(|\b(?:isHovered|isPressed)\b/i.test(v)) return true
        }
        return false
    }

    readonly property bool hasTapOrPressExpr: {
        var ex = effectiveData ? effectiveData.expressions : null
        if (!ex || typeof ex !== "object") return false
        for (var k in ex) {
            var v = ex[k]
            if (typeof v === "string" && /\b(?:press|toggle|cycle|steptoggle)\s*\(|\bisPressed\b/i.test(v)) return true
        }
        return false
    }

    readonly property bool hitboxEnabled: hitboxData ? (hitboxData.enabled !== false) : (wrapper.isEditMode ? true : (hasActions || hasInteractiveExpr))
    readonly property string hitboxMode: hitboxData && hitboxData.mode ? hitboxData.mode : "auto"
    readonly property real hitboxPadding: hitboxData && hitboxData.padding !== undefined ? Number(hitboxData.padding) : 0
    readonly property var _hitboxEvalCtx: ({
        scopeId: wrapper.scopeId || "@",
        objId: wrapper.stableObjId,
        baseValue: 0,
        isHovered: wrapper.isWidgetHovered,
        isPressed: wrapper.isWidgetPressed,
        isWidgetHovered: wrapper.isWidgetHovered,
        isWidgetPressed: wrapper.isWidgetPressed,
        screenName: wrapper.screenName || "",
        screenW: wrapper.screenWidth,
        screenH: wrapper.screenHeight,
        surfaceW: wrapper.screenWidth,
        surfaceH: wrapper.screenHeight,
        aspectRatio: wrapper.aspectRatio,
        isPortrait: wrapper.isPortrait,
        isFocusedScreen: wrapper.isFocusedScreen,
        monitorScale: wrapper.effectiveMonitorScale,
        displayScale: wrapper.displayScale
    })

    function _evalHitboxNumExpr(expr, fallbackVal) {
        if (expr && expr.trim() !== "" && typeof LockExpressionEngine !== "undefined") {
            var _e = LockExpressionEngine.contextRevision
            if (/\b(?:anim|morph)\s*\(/i.test(expr) && typeof LockAnimSlots !== "undefined") {
                var _a = LockAnimSlots.descsTick(LockAnimSlots.extractSlotDescriptors(expr), wrapper.scopeId || "@", wrapper.stableObjId, wrapper.screenName)
            }
            if (expr.indexOf("second") !== -1 || expr.indexOf("Second") !== -1 || expr.indexOf("dayProgress") !== -1) {
                var _s = LockExpressionEngine.secondRevision
            }
            var val = LockExpressionEngine.evalNode(expr, wrapper._hitboxEvalCtx)
            return (typeof val === "number" && isFinite(val)) ? val : fallbackVal
        }
        return fallbackVal
    }

    readonly property real effHitboxOffsetX: wrapper._evalHitboxNumExpr(
        wrapper.getExpr("hitboxOffsetX"),
        (hitboxData && hitboxData.offsetX !== undefined) ? Number(hitboxData.offsetX) : 0
    )
    readonly property real effHitboxOffsetY: wrapper._evalHitboxNumExpr(
        wrapper.getExpr("hitboxOffsetY"),
        (hitboxData && hitboxData.offsetY !== undefined) ? Number(hitboxData.offsetY) : 0
    )
    readonly property var effHitboxExplicitWidth: wrapper._evalHitboxNumExpr(
        wrapper.getExpr("hitboxWidth"),
        (hitboxData && hitboxData.width !== null && hitboxData.width !== undefined) ? Number(hitboxData.width) : null
    )
    readonly property var effHitboxExplicitHeight: wrapper._evalHitboxNumExpr(
        wrapper.getExpr("hitboxHeight"),
        (hitboxData && hitboxData.height !== null && hitboxData.height !== undefined) ? Number(hitboxData.height) : null
    )
    readonly property real hitboxOffsetX: effHitboxOffsetX
    readonly property real hitboxOffsetY: effHitboxOffsetY
    readonly property var hitboxExplicitWidth: effHitboxExplicitWidth
    readonly property var hitboxExplicitHeight: effHitboxExplicitHeight
    readonly property int hitboxCursorShape: (hitboxData && hitboxData.cursor === "pointer") || hasActions ? Qt.PointingHandCursor : Qt.ArrowCursor
    readonly property bool hitboxConsume: hitboxData && hitboxData.consume !== undefined ? !!hitboxData.consume : (hasActions ? true : false)
    readonly property string hitboxEnabledWhen: hitboxData && hitboxData.enabledWhen ? hitboxData.enabledWhen : ""

    readonly property bool _hitboxUsesTyping: Boolean(hitboxEnabledWhen && (hitboxEnabledWhen.indexOf("passwordLength") !== -1 || hitboxEnabledWhen.indexOf("isTypingPassword") !== -1 || hitboxEnabledWhen.indexOf("authState") !== -1))
    readonly property bool _hitboxUsesSecond: Boolean(hitboxEnabledWhen && (hitboxEnabledWhen.indexOf("second") !== -1 || hitboxEnabledWhen.indexOf("Second") !== -1 || hitboxEnabledWhen.indexOf("dayProgress") !== -1))
    readonly property bool hitboxConditionSatisfied: {
        if (!hitboxEnabledWhen || hitboxEnabledWhen.trim() === "") return true
        var _e = (typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.contextRevision : 0
        var _t = (_hitboxUsesTyping && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.typingRevision : 0
        var _s = (_hitboxUsesSecond && typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.secondRevision : 0
        return LockExpressionEngine.evalCondition(hitboxEnabledWhen, wrapper)
    }

    readonly property bool hitboxEffectiveEnabled: hitboxEnabled && ((wrapper.isEditMode && !wrapper.isInteractivePreview) || (conditionSatisfied && objOpacity > 0.01 && hitboxConditionSatisfied))

    signal tapped()
    signal doubleTapped()
    signal longPressed()
    signal pressedAction()
    signal releasedAction()
    signal hoverEntered()
    signal hoverExited()
    signal driverTapRequested()

    function getAction(eventName) {
        if (!actionsData || typeof actionsData !== "object") return ""
        return actionsData[eventName] || ""
    }

    readonly property var wrapperCtx: ({
        elementId: effectiveData ? (effectiveData.id || "") : "",
        scopeId: wrapper.scopeId || "@",
        depth: 0
    })

    onTapped: {
        wrapper.driverTapRequested()
        var act = getAction("onTap")
        if (act) LockActions.run(act, Object.assign({ eventName: "onTap" }, wrapperCtx))
    }
    onDoubleTapped: {
        var act = getAction("onDoubleTap")
        if (act) LockActions.run(act, Object.assign({ eventName: "onDoubleTap" }, wrapperCtx))
    }
    onLongPressed: {
        var act = getAction("onLongPress")
        if (act) LockActions.run(act, Object.assign({ eventName: "onLongPress" }, wrapperCtx))
    }
    onPressedAction: {
        var act = getAction("onPress")
        if (act) LockActions.run(act, Object.assign({ eventName: "onPress" }, wrapperCtx))
    }
    onReleasedAction: {
        var act = getAction("onRelease")
        if (act) LockActions.run(act, Object.assign({ eventName: "onRelease" }, wrapperCtx))
    }
    onHoverEntered: {
        var act = getAction("onHoverEnter")
        if (act) LockActions.run(act, Object.assign({ eventName: "onHoverEnter" }, wrapperCtx))
    }
    onHoverExited: {
        var act = getAction("onHoverExit")
        if (act) LockActions.run(act, Object.assign({ eventName: "onHoverExit" }, wrapperCtx))
    }

    function containsPoint(gx, gy) {
        if (!touchAreaItem) return false
        var lp = touchAreaItem.mapFromItem(null, gx, gy)
        var w = touchAreaItem.width
        var h = touchAreaItem.height
        if (w <= 0 || h <= 0) return false
        if (wrapper.hitboxMode === "ellipse") {
            var rx = w / 2
            var ry = h / 2
            var dx = (lp.x - rx) / rx
            var dy = (lp.y - ry) / ry
            return (dx * dx + dy * dy) <= 1.0
        }
        return lp.x >= 0 && lp.x <= w && lp.y >= 0 && lp.y <= h
    }

    property string objectDisplayName: (wrapper.objectData && wrapper.objectData.name) ? wrapper.objectData.name : I18n.t("lockscreen.widgets.unnamed_element", "Element")
    property real touchWidth: {
        var ms = wrapper.effectiveMonitorScale
        if (hitboxExplicitWidth !== null) return Math.max(1, hitboxExplicitWidth * ms)
        var w = wrapper.contentWidth + (hitboxPadding * ms * 2)
        return Math.max(20, wrapper.isSizeAnimating ? w : Math.round(w))
    }
    property real touchHeight: {
        var ms = wrapper.effectiveMonitorScale
        if (hitboxExplicitHeight !== null) return Math.max(1, hitboxExplicitHeight * ms)
        var h = wrapper.contentHeight + (hitboxPadding * ms * 2)
        return Math.max(14, wrapper.isSizeAnimating ? h : Math.round(h))
    }

    // Slot de contenido hijo
    default property alias content: innerContainer.data

    Item {
        id: innerContainer
        anchors.fill: parent
    }

    // Área táctil local de selección en modo edición y runtime
    Item {
        id: touchAreaItem
        readonly property real _scaledHitOffX: wrapper.hitboxOffsetX * wrapper.effectiveMonitorScale
        readonly property real _scaledHitOffY: wrapper.hitboxOffsetY * wrapper.effectiveMonitorScale
        readonly property real _hitRad: wrapper.objRotation * (Math.PI / 180.0)
        readonly property real _rotHitOffX: (_scaledHitOffX === 0 && _scaledHitOffY === 0) ? 0 : (_scaledHitOffX * Math.cos(_hitRad) - _scaledHitOffY * Math.sin(_hitRad))
        readonly property real _rotHitOffY: (_scaledHitOffX === 0 && _scaledHitOffY === 0) ? 0 : (_scaledHitOffX * Math.sin(_hitRad) + _scaledHitOffY * Math.cos(_hitRad))
        x: wrapper.isPositionAnimating ? (wrapper.objPosX + _rotHitOffX - wrapper.touchWidth / 2) : Math.round(wrapper.objPosX + _rotHitOffX - wrapper.touchWidth / 2)
        y: wrapper.isPositionAnimating ? (wrapper.objPosY + _rotHitOffY - wrapper.touchHeight / 2) : Math.round(wrapper.objPosY + _rotHitOffY - wrapper.touchHeight / 2)
        width: wrapper.touchWidth
        height: wrapper.touchHeight
        rotation: wrapper.objRotation
        transformOrigin: Item.Center

        PerspectiveTransform {
            id: touchPerspTransform
            originX: touchAreaItem.width * wrapper.objPivotX
            originY: touchAreaItem.height * wrapper.objPivotY
            perspX: wrapper.objPerspX
            perspY: wrapper.objPerspY
            focalDistance: wrapper.objPerspDist
        }
        transform: (wrapper.objPerspX !== 0 || wrapper.objPerspY !== 0) ? [touchPerspTransform] : []

        readonly property bool isObjectSelected: (wrapper.stateRef && wrapper.stableObjId !== "") ? wrapper.stateRef.isObjectSelected(wrapper.stableObjId) : false

        HoverHandler {
            id: widgetHoverHandler
            enabled: wrapper.hitboxEffectiveEnabled && !LockEnv.gamemodeActive
        }

        MouseArea {
            id: actionMouseArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            enabled: wrapper.isRuntimeInteractive && wrapper.hitboxEffectiveEnabled && (wrapper.hasActions || wrapper.hasTapOrPressExpr)
            cursorShape: wrapper.hitboxCursorShape

            function checkHit(mx, my) {
                if (wrapper.hitboxMode === "ellipse") {
                    var rx = width / 2
                    var ry = height / 2
                    if (rx <= 0 || ry <= 0) return false
                    var dx = (mx - rx) / rx
                    var dy = (my - ry) / ry
                    return (dx * dx + dy * dy) <= 1.0
                }
                return true
            }

            onPressed: mouse => {
                if (!checkHit(mouse.x, mouse.y)) {
                    mouse.accepted = false
                    return
                }
                wrapper.pressedAction()
                if (wrapper.hitboxConsume) {
                    mouse.accepted = true
                } else {
                    mouse.accepted = false
                }
            }
            onReleased: {
                wrapper.releasedAction()
            }
            onClicked: mouse => {
                if (!checkHit(mouse.x, mouse.y)) {
                    mouse.accepted = false
                    return
                }
                wrapper.tapped()
                if (wrapper.hitboxConsume) {
                    mouse.accepted = true
                } else {
                    mouse.accepted = false
                }
            }
            onDoubleClicked: mouse => {
                if (!checkHit(mouse.x, mouse.y)) {
                    mouse.accepted = false
                    return
                }
                wrapper.doubleTapped()
                if (wrapper.hitboxConsume) {
                    mouse.accepted = true
                } else {
                    mouse.accepted = false
                }
            }
            onPressAndHold: mouse => {
                if (!checkHit(mouse.x, mouse.y)) {
                    mouse.accepted = false
                    return
                }
                wrapper.longPressed()
                if (wrapper.hitboxConsume) {
                    mouse.accepted = true
                } else {
                    mouse.accepted = false
                }
            }
            onEntered: wrapper.hoverEntered()
            onExited: wrapper.hoverExited()
        }

        Loader {
            id: editOverlayLoader
            anchors.fill: parent
            active: wrapper.isEditMode
            sourceComponent: Component {
                Item {
                    anchors.fill: parent
                    readonly property bool touchHovered: touchMA.containsMouse
                    readonly property bool touchPressed: touchMA.pressed

        // Contorno sutil al pasar el cursor (Hover Figma Style)
        Rectangle {
            anchors.fill: parent
            color: "transparent"
            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
            border.width: 1
            radius: 4
            visible: touchMA.containsMouse && !touchAreaItem.isObjectSelected && wrapper.isEditMode && wrapper.stateRef && wrapper.stateRef.hudVisible
        }

        // Etiqueta flotante con el nombre de la capa
        Rectangle {
            visible: touchMA.containsMouse && !touchAreaItem.isObjectSelected && wrapper.isEditMode && wrapper.stateRef && wrapper.stateRef.hudVisible
            anchors.bottom: parent.top
            anchors.bottomMargin: 4
            anchors.left: parent.left
            height: 18
            implicitWidth: touchNameTxt.implicitWidth + 10
            radius: 4
            color: Theme.accent

            Text {
                id: touchNameTxt
                anchors.centerIn: parent
                text: wrapper.objectDisplayName
                color: Theme.surface
                font { family: Theme.fontFamily; pixelSize: 9; bold: true }
            }
        }

        // Contorno punteado de hitbox en modo edición (T3.7)
        Shape {
            anchors.fill: parent
            visible: wrapper.isEditMode && touchAreaItem.isObjectSelected && (wrapper.hitboxData !== null || wrapper.hasActions) && wrapper.hitboxEffectiveEnabled && wrapper.hitboxMode !== "ellipse"
            antialiasing: true

            ShapePath {
                strokeColor: Theme.accent
                strokeWidth: 1.5
                strokeStyle: ShapePath.DashLine
                dashPattern: [3, 3]
                fillColor: "transparent"
                startX: 0
                startY: 0
                PathLine { x: touchAreaItem.width; y: 0 }
                PathLine { x: touchAreaItem.width; y: touchAreaItem.height }
                PathLine { x: 0; y: touchAreaItem.height }
                PathLine { x: 0; y: 0 }
            }
        }

        Shape {
            anchors.fill: parent
            visible: wrapper.isEditMode && touchAreaItem.isObjectSelected && (wrapper.hitboxData !== null || wrapper.hasActions) && wrapper.hitboxEffectiveEnabled && wrapper.hitboxMode === "ellipse"
            antialiasing: true

            ShapePath {
                strokeColor: Theme.accent
                strokeWidth: 1.5
                strokeStyle: ShapePath.DashLine
                dashPattern: [3, 3]
                fillColor: "transparent"
                startX: touchAreaItem.width
                startY: touchAreaItem.height / 2

                PathAngleArc {
                    centerX: touchAreaItem.width / 2
                    centerY: touchAreaItem.height / 2
                    radiusX: touchAreaItem.width / 2
                    radiusY: touchAreaItem.height / 2
                    startAngle: 0
                    sweepAngle: 360
                    moveToStart: true
                }
            }
        }

        MouseArea {
            id: touchMA
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            enabled: wrapper.isEditMode && !wrapper.isInteractivePreview && wrapper.objectData !== null && wrapper.stateRef && wrapper.stateRef.hudVisible && !wrapper.isEffectivelyLocked && !(wrapper.stateRef && wrapper.stateRef.spacePressed)
            cursorShape: _extDragStarted ? Qt.ClosedHandCursor : Qt.PointingHandCursor
            preventStealing: true

            property var _extGizmo: null
            property real _extStartCanvasX: 0
            property real _extStartCanvasY: 0
            property bool _extDragEligible: false
            property bool _extDragStarted: false

            onPressed: mouse => {
                _extDragEligible = false
                _extDragStarted = false
                _extGizmo = null
                if (wrapper.screen && wrapper.stateRef) {
                    wrapper.stateRef.setActiveScreenDirectly(wrapper.screen)
                }
                if (wrapper.objectData && wrapper.stateRef) {
                    if (mouse.button === Qt.RightButton) {
                        if (!wrapper.stateRef.isObjectSelected(wrapper.objectData.id)) {
                            wrapper.stateRef.selectObject(wrapper.objectData.id, false)
                        }
                        var gPos = mapToItem(null, mouse.x, mouse.y)
                        wrapper.stateRef.showContextMenu(gPos.x, gPos.y, wrapper.objectData.id)
                        mouse.accepted = true
                        return
                    }
                    var isMulti = !!((mouse.modifiers & Qt.ShiftModifier) || (wrapper.stateRef && wrapper.stateRef.shiftPressed))
                    if (!isMulti && wrapper.objectData.groupId && (!wrapper.stateRef.selectedObjectId || (wrapper.stateRef.selectedObjectId !== wrapper.objectData.groupId && wrapper.stateRef.selectedObjectId !== wrapper.objectData.id))) {
                        var winPt = mapToItem(null, mouse.x, mouse.y)
                        var panX = (wrapper.stateRef.canvasPanX !== undefined) ? wrapper.stateRef.canvasPanX : 0
                        var panY = (wrapper.stateRef.canvasPanY !== undefined) ? wrapper.stateRef.canvasPanY : 0
                        var cZoom = (wrapper.stateRef.canvasZoom !== undefined && wrapper.stateRef.canvasZoom > 0.001) ? wrapper.stateRef.canvasZoom : 1.0
                        wrapper.stateRef.selectObject(wrapper.objectData.groupId, false)
                        if (typeof wrapper.stateRef.noteGroupAutoSelect === "function") {
                            wrapper.stateRef.noteGroupAutoSelect(
                                wrapper.objectData.groupId,
                                (winPt.x - panX) / cZoom,
                                (winPt.y - panY) / cZoom,
                                wrapper.objectData.id
                            )
                        }
                    } else {
                        wrapper.stateRef.selectObject(wrapper.objectData.id, isMulti)
                    }
                    wrapper.stateRef.requestEditorFocus()

                    if (!isMulti && mouse.button === Qt.LeftButton && typeof wrapper.stateRef.getGizmoForScreen === "function") {
                        var g = wrapper.stateRef.getGizmoForScreen(wrapper.screenName)
                        if (g && typeof g.mapToCanvas === "function") {
                            var cg = g.mapToCanvas(touchMA, mouse.x, mouse.y)
                            _extGizmo = g
                            _extStartCanvasX = cg.x
                            _extStartCanvasY = cg.y
                            _extDragEligible = true
                        }
                    }
                }
                mouse.accepted = true
            }
            onDoubleClicked: mouse => {
                if (mouse.button !== Qt.LeftButton) return
                _extDragEligible = false
                if (wrapper.objectData && wrapper.stateRef) {
                    if (typeof wrapper.stateRef.clearPendingGroupAutoSelect === "function") {
                        wrapper.stateRef.clearPendingGroupAutoSelect()
                    }
                    wrapper.stateRef.selectObject(wrapper.objectData.id, false)
                    wrapper.stateRef.requestEditorFocus()
                }
                mouse.accepted = true
            }
            onPositionChanged: mouse => {
                if (pressed && _extDragEligible && _extGizmo && wrapper.stateRef && !wrapper.stateRef.spacePressed) {
                    var cg = _extGizmo.mapToCanvas(touchMA, mouse.x, mouse.y)
                    if (!_extDragStarted) {
                        if (Math.hypot(cg.x - _extStartCanvasX, cg.y - _extStartCanvasY) > 4) {
                            _extDragStarted = true
                            if (typeof wrapper.stateRef.clearPendingGroupAutoSelect === "function") {
                                wrapper.stateRef.clearPendingGroupAutoSelect()
                            }
                            _extGizmo.beginExternalDrag(_extStartCanvasX, _extStartCanvasY)
                        } else {
                            return
                        }
                    }
                    if (_extDragStarted) {
                        _extGizmo.moveExternalDrag(cg.x, cg.y)
                    }
                    return
                }
                if (wrapper.stateRef && wrapper.stateRef.altPressed && wrapper.objectData) {
                    wrapper.stateRef.computeAltMeasure(wrapper.objectData.id, wrapper.screenWidth, wrapper.screenHeight)
                }
            }
            onReleased: {
                if (_extDragStarted && _extGizmo) {
                    _extGizmo.endExternalDrag()
                }
                _extDragStarted = false
                _extDragEligible = false
                _extGizmo = null
            }
            onCanceled: {
                if (_extDragStarted && _extGizmo) {
                    _extGizmo.cancelExternalDrag()
                }
                _extDragStarted = false
                _extDragEligible = false
                _extGizmo = null
            }
            onExited: {
                if (wrapper.stateRef) {
                    wrapper.stateRef.clearAltMeasure()
                }
            }
        }
                }
            }
        }
    }
}
