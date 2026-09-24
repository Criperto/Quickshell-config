import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import Quickshell.Services.Mpris
import quickshell 1.0
import ".."

Item {
    id: root
    anchors.fill: parent
    width: root.screenWidth
    height: root.screenHeight

    property var shapeData: null
    property alias objectData: root.shapeData
    property var stateRef: null
    property var wallpaperItem: null
    property string wallpaperPath: ""
    property real screenWidth: 1920
    property real screenHeight: 1080
    property real monitorScaleFactor: 1.0
    property var screen: null

    // Parallax del fondo de pantalla
    property real wallpaperParallaxX: 0
    property real wallpaperParallaxY: 0
    property real wallpaperZoomFactor: 1.0
    property bool isEditMode: false

    readonly property var effectiveData: (root.isSelected && root.stateRef) ? root.stateRef : (shapeData ? shapeData : null)
    readonly property bool isMask: effectiveData ? (effectiveData.isMask ?? false) : false
    readonly property string maskTargetId: effectiveData ? (effectiveData.maskTargetId ?? "") : ""

    // ── MPRIS & Reproductor Multimedia ──
    property var playerOverride: undefined
    readonly property var player: playerOverride !== undefined ? playerOverride : (typeof MediaPrefs !== "undefined" ? MediaPrefs.pick(Mpris.players.values) : null)
    readonly property bool hasPlayer: player !== null
    readonly property bool hideWhenNoMedia: effectiveData ? (effectiveData.hideWhenNoMedia ?? false) : false

    // ── Propiedades de Forma ──
    readonly property string shapeType: effectiveData ? (effectiveData.shapeType ?? "rectangle") : "rectangle"
    readonly property bool isCircle: shapeType === "circle"
    readonly property real radiusUniform: effectiveData ? (effectiveData.radiusUniform ?? 16.0) : 16.0
    readonly property bool radiusIndependent: effectiveData ? (effectiveData.radiusIndependent ?? false) : false
    readonly property real radiusTopLeft: effectiveData ? (effectiveData.radiusTopLeft ?? (effectiveData.radiusUniform ?? 16.0)) : 16.0
    readonly property real radiusTopRight: effectiveData ? (effectiveData.radiusTopRight ?? (effectiveData.radiusUniform ?? 16.0)) : 16.0
    readonly property real radiusBottomRight: effectiveData ? (effectiveData.radiusBottomRight ?? (effectiveData.radiusUniform ?? 16.0)) : 16.0
    readonly property real radiusBottomLeft: effectiveData ? (effectiveData.radiusBottomLeft ?? (effectiveData.radiusUniform ?? 16.0)) : 16.0

    // Polígono / Triángulo
    readonly property int polygonSides: effectiveData ? (effectiveData.polygonSides ?? 3) : 3
    readonly property real polygonRadius: effectiveData ? (effectiveData.polygonRadius ?? 0.0) : 0.0

    // Círculo / Arco / Dona
    readonly property real circleStart: effectiveData ? (effectiveData.circleStart ?? 0.0) : 0.0
    readonly property real circleSweep: effectiveData ? (effectiveData.circleSweep ?? 360.0) : 360.0
    readonly property real circleRatio: effectiveData ? (effectiveData.circleRatio ?? 0.0) : 0.0

    // Estrella
    readonly property int starPoints: effectiveData ? (effectiveData.starPoints ?? 5) : 5
    readonly property real starRatio: effectiveData ? (effectiveData.starRatio ?? 0.382) : 0.382
    readonly property real starRadius: effectiveData ? (effectiveData.starRadius ?? 0.0) : 0.0

    // ── Dimensiones y Transformación ──
    readonly property real baseW: effectiveData ? (effectiveData.baseWidth ?? 240) : 240
    readonly property real baseH: effectiveData ? (effectiveData.baseHeight ?? 160) : 160
    readonly property real objScaleX: effectiveData ? (effectiveData.scaleX ?? 1.0) : 1.0
    readonly property real objScaleY: effectiveData ? (effectiveData.scaleY ?? 1.0) : 1.0
    readonly property real objUniformScale: effectiveData ? (effectiveData.uniformScale ?? 1.0) : 1.0
    readonly property real objRotation: (effectiveData ? (effectiveData.rotation ?? 0.0) : 0.0) + (parentGroup ? parentGroupRotation : 0.0)
    readonly property real objPerspX: (effectiveData ? (effectiveData.perspectiveX ?? 0.0) : 0.0) + (parentGroup ? parentGroupPerspX : 0.0)
    readonly property real objPerspY: (effectiveData ? (effectiveData.perspectiveY ?? 0.0) : 0.0) + (parentGroup ? parentGroupPerspY : 0.0)
    readonly property real objPerspDist: parentGroup ? parentGroupPerspDist : (effectiveData ? (effectiveData.perspectiveDistance ?? 800.0) : 800.0)
    readonly property real objOpacity: effectiveData ? (effectiveData.elementOpacity ?? 1.0) : 1.0

    readonly property var _objectsRef: (root.stateRef && root.stateRef.objects) ? root.stateRef.objects : []
    readonly property var parentGroup: {
        var _ = _objectsRef
        if (!effectiveData || !effectiveData.groupId || !root.stateRef) return null
        return root.stateRef.getObjectById(effectiveData.groupId)
    }
    readonly property bool isParentGroupSelected: root.stateRef && effectiveData && root.stateRef.selectedObjectId === effectiveData.groupId

    // ── Bloqueo de Posición (heredado del grupo si aplica) ──
    readonly property bool isParentGroupLocked: isParentGroupSelected ? (root.stateRef.locked ?? false) : (parentGroup ? (parentGroup.locked ?? false) : false)
    readonly property bool isEffectivelyLocked: (effectiveData ? (effectiveData.locked ?? false) : false) || isParentGroupLocked

    // ── Posición con Parallax Desacoplable durante la Edición (heredado del grupo si aplica) ──
    readonly property bool isParentGroupParallax: isParentGroupSelected ? (root.stateRef.parallaxFollow ?? false) : (parentGroup ? (parentGroup.parallaxFollow ?? false) : false)
    readonly property real parentGroupParallaxFactor: isParentGroupSelected ? (root.stateRef.parallaxFactor ?? 1.0) : (parentGroup ? (parentGroup.parallaxFactor ?? 1.0) : 1.0)
    readonly property bool parallaxFollow: isParentGroupParallax || (effectiveData ? (effectiveData.parallaxFollow ?? false) : false)
    readonly property real parallaxFactor: isParentGroupParallax ? parentGroupParallaxFactor : (effectiveData ? (effectiveData.parallaxFactor ?? 1.0) : 1.0)
    // Controlled by LockSurface.effectiveParallaxEnabled — gates both scale and
    // position simultaneously so zoom + displacement animate in parallel
    property bool parallaxEnabled: true

    readonly property bool isParallaxActive: parallaxFollow && root.parallaxEnabled && (!root.stateRef || !root.stateRef.isInteracting)
    readonly property real targetParallaxScale: isParallaxActive ? (1.0 + (root.wallpaperZoomFactor - 1.0) * root.parallaxFactor) : 1.0
    property real effectiveParallaxScale: 1.0
    Binding { target: root; property: "effectiveParallaxScale"; value: root.targetParallaxScale }

    readonly property bool responsiveScale: {
        if (isParentGroupSelected) return root.stateRef.responsiveScale ?? false
        if (parentGroup) return parentGroup.responsiveScale ?? false
        return effectiveData ? (effectiveData.responsiveScale ?? true) : true
    }
    readonly property real effectiveMonitorScale: responsiveScale ? root.monitorScaleFactor : 1.0
    function getGroupWorldPos(grp) {
        if (!grp) return { x: Math.round(root.screenWidth * 0.5), y: Math.round(root.screenHeight * 0.5), rot: 0.0, scaleX: 1.0, scaleY: 1.0 }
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
        return { x: Math.round(rx * root.screenWidth), y: Math.round(ry * root.screenHeight), rot: rot, scaleX: sx, scaleY: sy }
    }

    readonly property var parentGroupWorldPos: getGroupWorldPos(parentGroup)
    readonly property real groupRatioX: isParentGroupSelected ? root.stateRef.posX_ratio : (parentGroup ? (parentGroup.posX_ratio ?? 0.5) : 0.5)
    readonly property real groupRatioY: isParentGroupSelected ? root.stateRef.posY_ratio : (parentGroup ? (parentGroup.posY_ratio ?? 0.5) : 0.5)

    readonly property real parentGroupScaleX: isParentGroupSelected ? (root.stateRef.scaleX ?? 1.0) : (parentGroup ? (parentGroup.scaleX ?? 1.0) : 1.0)
    readonly property real parentGroupScaleY: isParentGroupSelected ? (root.stateRef.scaleY ?? 1.0) : (parentGroup ? (parentGroup.scaleY ?? 1.0) : 1.0)
    readonly property real parentGroupUniformScale: isParentGroupSelected ? (root.stateRef.uniformScale ?? 1.0) : (parentGroup ? (parentGroup.uniformScale ?? 1.0) : 1.0)
    readonly property real parentGroupRotation: parentGroup ? parentGroupWorldPos.rot : 0.0
    readonly property real parentGroupPerspX: isParentGroupSelected ? (root.stateRef.perspectiveX ?? 0.0) : (parentGroup ? (parentGroup.perspectiveX ?? 0.0) : 0.0)
    readonly property real parentGroupPerspY: isParentGroupSelected ? (root.stateRef.perspectiveY ?? 0.0) : (parentGroup ? (parentGroup.perspectiveY ?? 0.0) : 0.0)
    readonly property real parentGroupPerspDist: isParentGroupSelected ? (root.stateRef.perspectiveDistance ?? 800.0) : (parentGroup ? (parentGroup.perspectiveDistance ?? 800.0) : 800.0)
    readonly property real effGroupScaleX: parentGroup ? parentGroupWorldPos.scaleX : 1.0
    readonly property real effGroupScaleY: parentGroup ? parentGroupWorldPos.scaleY : 1.0

    readonly property real contentW: Math.max(10, baseW * objScaleX * objUniformScale * effGroupScaleX * effectiveParallaxScale * effectiveMonitorScale)
    readonly property real contentH: Math.max(10, baseH * objScaleY * objUniformScale * effGroupScaleY * effectiveParallaxScale * effectiveMonitorScale)

    readonly property bool isSelected: root.shapeData ? (root.stateRef && root.stateRef.selectedObjectId === root.shapeData.id && root.visible) : true

    onIsSelectedChanged: {
        if (root.isSelected && root.stateRef && root.visible) {
            root.stateRef.activeContentWidth = root.baseW
            root.stateRef.activeContentHeight = root.baseH
        }
    }
    onContentWChanged: {
        if (root.isSelected && root.stateRef && root.visible) {
            root.stateRef.activeContentWidth = root.baseW
        }
    }
    onContentHChanged: {
        if (root.isSelected && root.stateRef && root.visible) {
            root.stateRef.activeContentHeight = root.baseH
        }
    }
    Component.onCompleted: {
        if (root.isSelected && root.stateRef && root.visible) {
            root.stateRef.activeContentWidth = root.baseW
            root.stateRef.activeContentHeight = root.baseH
        }
    }

    readonly property real basePosX: {
        if (parentGroup) {
            var grpPos = parentGroupWorldPos
            var unrotX = (effectiveData.groupOffsetX ?? 0) * grpPos.scaleX
            var unrotY = (effectiveData.groupOffsetY ?? 0) * grpPos.scaleY
            var rad = grpPos.rot * (Math.PI / 180.0)
            var rotX = unrotX * Math.cos(rad) - unrotY * Math.sin(rad)
            return grpPos.x + Math.round(rotX)
        }
        return effectiveData ? Math.round((effectiveData.posX_ratio ?? 0.5) * root.screenWidth) : Math.round(root.screenWidth / 2)
    }
    readonly property real basePosY: {
        if (parentGroup) {
            var grpPos = parentGroupWorldPos
            var unrotX = (effectiveData.groupOffsetX ?? 0) * grpPos.scaleX
            var unrotY = (effectiveData.groupOffsetY ?? 0) * grpPos.scaleY
            var rad = grpPos.rot * (Math.PI / 180.0)
            var rotY = unrotX * Math.sin(rad) + unrotY * Math.cos(rad)
            return grpPos.y + Math.round(rotY)
        }
        return effectiveData ? Math.round((effectiveData.posY_ratio ?? 0.5) * root.screenHeight) : Math.round(root.screenHeight / 2)
    }

    // Objetivo de parallax (desplazamiento del wallpaper + expansión radial por zoom alrededor del centro)
    readonly property real zoomOffsetX: (basePosX - root.screenWidth / 2) * (root.wallpaperZoomFactor - 1.0)
    readonly property real zoomOffsetY: (basePosY - root.screenHeight / 2) * (root.wallpaperZoomFactor - 1.0)

    readonly property real targetParallaxX: isParallaxActive ? ((wallpaperParallaxX + zoomOffsetX) * parallaxFactor) : 0
    readonly property real targetParallaxY: isParallaxActive ? ((wallpaperParallaxY + zoomOffsetY) * parallaxFactor) : 0

    // Propiedad animable (recibe el target via Binding)
    property real effectiveParallaxX: 0
    property real effectiveParallaxY: 0

    Binding { target: root; property: "effectiveParallaxX"; value: root.targetParallaxX }
    Binding { target: root; property: "effectiveParallaxY"; value: root.targetParallaxY }


    readonly property real objPosX: basePosX + effectiveParallaxX
    readonly property real objPosY: basePosY + effectiveParallaxY

    // ── Colores de Relleno y Trazado ──
    readonly property color objFillColor: {
        if (!effectiveData) return ColorUtils.resolveColorWithAlpha("surface", 1.0)
        if (effectiveData.isCustomColor) {
            return Qt.hsva(effectiveData.customHue ?? 0, effectiveData.customSat ?? 0, effectiveData.customVal ?? 1, effectiveData.fillAlpha ?? 1.0)
        }
        return ColorUtils.resolveColorWithAlpha(effectiveData.textColorChoice ?? "surface", effectiveData.fillAlpha ?? 1.0)
    }

    readonly property color effectiveFillColor: root.objBlurEnabled
        ? Qt.hsva(objFillColor.hsvHue, objFillColor.hsvSaturation, objFillColor.hsvValue, root.objGlassTintOpacity)
        : objFillColor

    readonly property bool objStrokeEnabled: (!root.isMask) && (effectiveData ? (effectiveData.strokeEnabled ?? false) : false)
    readonly property real objStrokeWidth: effectiveData ? (effectiveData.strokeWidth ?? 1.5) : 1.5
    readonly property color objStrokeColor: {
        if (!effectiveData) return Theme.accent
        if (effectiveData.isCustomStrokeColor) {
            return Qt.hsva(effectiveData.customStrokeHue ?? 0, effectiveData.customStrokeSat ?? 0, effectiveData.customStrokeVal ?? 1, 1.0)
        }
        return ColorUtils.resolveColor(effectiveData.strokeColorChoice ?? "accent")
    }

    // ── Sombra Proyectada ──
    readonly property bool objShadowEnabled: (!root.isMask) && (effectiveData ? (effectiveData.shadowEnabled ?? false) : false)
    readonly property real objShadowOffsetX: effectiveData ? (effectiveData.shadowOffsetX ?? 4.0) : 4.0
    readonly property real objShadowOffsetY: effectiveData ? (effectiveData.shadowOffsetY ?? 6.0) : 6.0
    readonly property real objShadowBlur: effectiveData ? (effectiveData.shadowBlur ?? 0.5) : 0.5
    readonly property color objShadowColor: {
        if (!effectiveData) return Qt.rgba(0, 0, 0, 0.85)
        var a = effectiveData.customShadowAlpha ?? 0.85
        if (effectiveData.isCustomShadowColor) {
            return Qt.hsva(effectiveData.customShadowHue ?? 0, effectiveData.customShadowSat ?? 0, effectiveData.customShadowVal ?? 0, a)
        }
        return ColorUtils.resolveColorWithAlpha(effectiveData.shadowColorChoice ?? "black", a)
    }

    // ── Frosted Glass ──
    readonly property bool objBlurEnabled: (!root.isMask) && (effectiveData ? (effectiveData.blurEnabled ?? false) : false)
    readonly property real objBlurAmount: effectiveData ? (effectiveData.blurAmount ?? 0.85) : 0.85
    readonly property real objBlurMax: effectiveData ? (effectiveData.blurMax ?? 48.0) : 48.0
    readonly property real objGlassTintOpacity: effectiveData ? (effectiveData.glassTintOpacity ?? 0.35) : 0.35

    visible: {
        var baseVis = shapeData ? (shapeData.visible !== false) : (effectiveData ? (effectiveData.visible !== false) : true)
        if (!baseVis) return false
        if (root.isEditMode) return true
        if (root.hideWhenNoMedia) {
            if (!root.hasPlayer || !root.player.trackTitle) return false
        }
        return true
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 1. CAPA DE SOMBRA EXTERIOR
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        anchors.fill: parent
        visible: !root.isMask && root.objShadowEnabled

        Item {
            id: shadowInnerContainer
            x: Math.round(root.objPosX + root.objShadowOffsetX - root.contentW / 2)
            y: Math.round(root.objPosY + root.objShadowOffsetY - root.contentH / 2)
            width: root.contentW
            height: root.contentH
            rotation: root.objRotation
            opacity: root.objOpacity
            transformOrigin: Item.Center
            smooth: true
            antialiasing: true

            transform: PerspectiveTransform {
                originX: shadowInnerContainer.width / 2
                originY: shadowInnerContainer.height / 2
                perspX: root.objPerspX
                perspY: root.objPerspY
                focalDistance: root.objPerspDist
            }

            // Sombra para Rectángulo (Radio Unificado)
            Rectangle {
                anchors.fill: parent
                visible: root.shapeType === "rectangle" && !root.radiusIndependent
                color: root.objShadowColor
                radius: root.radiusUniform
                antialiasing: true
                smooth: true

                layer.enabled: root.objShadowBlur > 0.0
                layer.effect: MultiEffect {
                    blurEnabled: root.objShadowBlur > 0.0
                    blur: root.objShadowBlur
                    blurMax: 48.0
                }
            }

            // Sombra para Rectángulo (Radio Independiente)
            Shape {
                id: shadowRectIndepShape
                anchors.fill: parent
                visible: root.shapeType === "rectangle" && root.radiusIndependent
                layer.enabled: true
                layer.smooth: true
                layer.samples: 4
                smooth: true
                layer.effect: MultiEffect {
                    blurEnabled: root.objShadowBlur > 0.0
                    blur: root.objShadowBlur
                    blurMax: 48.0
                }
                ShapePath {
                    fillColor: root.objShadowColor
                    strokeColor: "transparent"
                    strokeWidth: 0
                    startX: root.radiusTopLeft; startY: 0
                    PathLine { x: shadowInnerContainer.width - root.radiusTopRight; y: 0 }
                    PathArc {
                        x: shadowInnerContainer.width; y: root.radiusTopRight
                        radiusX: root.radiusTopRight; radiusY: root.radiusTopRight
                    }
                    PathLine { x: shadowInnerContainer.width; y: shadowInnerContainer.height - root.radiusBottomRight }
                    PathArc {
                        x: shadowInnerContainer.width - root.radiusBottomRight; y: shadowInnerContainer.height
                        radiusX: root.radiusBottomRight; radiusY: root.radiusBottomRight
                    }
                    PathLine { x: root.radiusBottomLeft; y: shadowInnerContainer.height }
                    PathArc {
                        x: 0; y: shadowInnerContainer.height - root.radiusBottomLeft
                        radiusX: root.radiusBottomLeft; radiusY: root.radiusBottomLeft
                    }
                    PathLine { x: 0; y: root.radiusTopLeft }
                    PathArc {
                        x: root.radiusTopLeft; y: 0
                        radiusX: root.radiusTopLeft; radiusY: root.radiusTopLeft
                    }
                }
            }

            // Sombra para Círculo / Elipse / Arco
            Shape {
                id: shadowCircleShape
                anchors.fill: parent
                visible: root.shapeType === "circle"
                layer.enabled: true
                layer.smooth: true
                layer.samples: 4
                smooth: true
                layer.effect: MultiEffect {
                    blurEnabled: root.objShadowBlur > 0.0
                    blur: root.objShadowBlur
                    blurMax: 48.0
                }
                ShapePath {
                    fillColor: root.objShadowColor
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathSvg {
                        path: ShapeGeometryUtils.getCircleArcSvg(shadowCircleShape.width, shadowCircleShape.height, root.circleStart, root.circleSweep, root.circleRatio, 0)
                    }
                }
            }

            // Sombra para Polígono / Triángulo
            Shape {
                id: shadowTriShape
                anchors.fill: parent
                visible: root.shapeType === "triangle" || root.shapeType === "polygon"
                layer.enabled: true
                layer.smooth: true
                layer.samples: 4
                smooth: true
                layer.effect: MultiEffect {
                    blurEnabled: root.objShadowBlur > 0.0
                    blur: root.objShadowBlur
                    blurMax: 48.0
                }
                ShapePath {
                    fillColor: root.objShadowColor
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathSvg {
                        path: ShapeGeometryUtils.getPolygonSvg(shadowTriShape.width, shadowTriShape.height, root.polygonSides, root.polygonRadius, 0)
                    }
                }
            }

            // Sombra para Estrella
            Shape {
                id: shadowStarShape
                anchors.fill: parent
                visible: root.shapeType === "star"
                layer.enabled: true
                layer.smooth: true
                layer.samples: 4
                smooth: true
                layer.effect: MultiEffect {
                    blurEnabled: root.objShadowBlur > 0.0
                    blur: root.objShadowBlur
                    blurMax: 48.0
                }
                ShapePath {
                    fillColor: root.objShadowColor
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathSvg {
                        path: ShapeGeometryUtils.getStarSvg(shadowStarShape.width, shadowStarShape.height, root.starPoints, root.starRatio, root.starRadius, 0)
                    }
                }
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 1.5. CAPA DE DESENFOQUE FROSTED GLASS
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        id: wallpaperSourceItem
        anchors.fill: parent
        width: root.screenWidth
        height: root.screenHeight
        visible: false
        layer.enabled: true
        layer.smooth: true
        clip: true

        Image {
            source: root.wallpaperPath !== "" ? root.wallpaperPath : (root.wallpaperItem ? root.wallpaperItem.source : "")
            fillMode: Image.PreserveAspectCrop
            smooth: true
            x: root.wallpaperItem ? root.wallpaperItem.x : 0
            y: root.wallpaperItem ? root.wallpaperItem.y : 0
            width: root.wallpaperItem ? root.wallpaperItem.width : root.screenWidth
            height: root.wallpaperItem ? root.wallpaperItem.height : root.screenHeight
            sourceSize: root.wallpaperItem ? root.wallpaperItem.sourceSize : Qt.size(Math.ceil(root.screenWidth * 1.15), Math.ceil(root.screenHeight * 1.15))
        }
    }

    MultiEffect {
        id: blurredWallpaper
        anchors.fill: parent
        width: root.screenWidth
        height: root.screenHeight
        visible: false
        source: wallpaperSourceItem
        blurEnabled: root.objBlurEnabled && HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
        blur: root.objBlurAmount
        blurMax: root.objBlurMax
    }

    Item {
        id: shapeStencilMask
        anchors.fill: parent
        width: root.screenWidth
        height: root.screenHeight
        visible: false
        layer.enabled: true
        layer.smooth: true

        Item {
            id: stencilInnerContainer
            x: Math.round(root.objPosX - root.contentW / 2)
            y: Math.round(root.objPosY - root.contentH / 2)
            width: root.contentW
            height: root.contentH
            rotation: root.objRotation
            transformOrigin: Item.Center

            transform: PerspectiveTransform {
                originX: stencilInnerContainer.width / 2
                originY: stencilInnerContainer.height / 2
                perspX: root.objPerspX
                perspY: root.objPerspY
                focalDistance: root.objPerspDist
            }

            Rectangle {
                anchors.fill: parent
                visible: root.shapeType === "rectangle" && !root.radiusIndependent
                color: "#ffffff"
                radius: root.radiusUniform
            }

            Shape {
                id: stencilRectIndepShape
                anchors.fill: parent
                visible: root.shapeType === "rectangle" && root.radiusIndependent
                layer.enabled: true
                layer.smooth: true
                ShapePath {
                    fillColor: "#ffffff"
                    strokeColor: "transparent"
                    strokeWidth: 0
                    startX: root.radiusTopLeft; startY: 0
                    PathLine { x: stencilInnerContainer.width - root.radiusTopRight; y: 0 }
                    PathArc {
                        x: stencilInnerContainer.width; y: root.radiusTopRight
                        radiusX: root.radiusTopRight; radiusY: root.radiusTopRight
                    }
                    PathLine { x: stencilInnerContainer.width; y: stencilInnerContainer.height - root.radiusBottomRight }
                    PathArc {
                        x: stencilInnerContainer.width - root.radiusBottomRight; y: stencilInnerContainer.height
                        radiusX: root.radiusBottomRight; radiusY: root.radiusBottomRight
                    }
                    PathLine { x: root.radiusBottomLeft; y: stencilInnerContainer.height }
                    PathArc {
                        x: 0; y: stencilInnerContainer.height - root.radiusBottomLeft
                        radiusX: root.radiusBottomLeft; radiusY: root.radiusBottomLeft
                    }
                    PathLine { x: 0; y: root.radiusTopLeft }
                    PathArc {
                        x: root.radiusTopLeft; y: 0
                        radiusX: root.radiusTopLeft; radiusY: root.radiusTopLeft
                    }
                }
            }

            // Máscara para Círculo / Elipse / Arco
            Shape {
                id: maskCircleShape
                anchors.fill: parent
                visible: root.shapeType === "circle"
                layer.enabled: true
                layer.smooth: true
                ShapePath {
                    fillColor: "#ffffff"
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathSvg {
                        path: ShapeGeometryUtils.getCircleArcSvg(maskCircleShape.width, maskCircleShape.height, root.circleStart, root.circleSweep, root.circleRatio, 0)
                    }
                }
            }

            // Máscara para Polígono / Triángulo
            Shape {
                id: maskTriShape
                anchors.fill: parent
                visible: root.shapeType === "triangle" || root.shapeType === "polygon"
                layer.enabled: true
                layer.smooth: true
                ShapePath {
                    fillColor: "#ffffff"
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathSvg {
                        path: ShapeGeometryUtils.getPolygonSvg(maskTriShape.width, maskTriShape.height, root.polygonSides, root.polygonRadius, 0)
                    }
                }
            }

            // Máscara para Estrella
            Shape {
                id: maskStarShape
                anchors.fill: parent
                visible: root.shapeType === "star"
                layer.enabled: true
                layer.smooth: true
                ShapePath {
                    fillColor: "#ffffff"
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathSvg {
                        path: ShapeGeometryUtils.getStarSvg(maskStarShape.width, maskStarShape.height, root.starPoints, root.starRatio, root.starRadius, 0)
                    }
                }
            }
        }
    }

    MultiEffect {
        anchors.fill: parent
        width: root.screenWidth
        height: root.screenHeight
        visible: !root.isMask && root.objBlurEnabled && (root.wallpaperPath !== "" || root.wallpaperItem !== null)
        source: blurredWallpaper
        maskSource: shapeStencilMask
        maskEnabled: true
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 2. FORMA GEOMÉTRICA PRINCIPAL
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        anchors.fill: parent
        opacity: root.objOpacity

        Item {
            id: shapeContainer
            x: Math.round(root.objPosX - root.contentW / 2)
            y: Math.round(root.objPosY - root.contentH / 2)
            width: root.contentW
            height: root.contentH
            rotation: root.objRotation
            transformOrigin: Item.Center
            smooth: true
            antialiasing: true

            transform: PerspectiveTransform {
                originX: shapeContainer.width / 2
                originY: shapeContainer.height / 2
                perspX: root.objPerspX
                perspY: root.objPerspY
                focalDistance: root.objPerspDist
            }

            // ── A. RECTÁNGULO CON RADIO UNIFICADO O POR ESQUINA ──
            Item {
                anchors.fill: parent
                visible: root.shapeType === "rectangle"

                // Modo Radio Unificado
                Rectangle {
                    anchors.fill: parent
                    visible: !root.radiusIndependent
                    color: root.isMask ? "transparent" : root.effectiveFillColor
                    radius: root.radiusUniform
                    antialiasing: true
                    smooth: true
                    border.color: (!root.isMask && root.objStrokeEnabled) ? root.objStrokeColor : "transparent"
                    border.width: (!root.isMask && root.objStrokeEnabled) ? root.objStrokeWidth : 0
                }

                // Modo Radio Independiente por Esquina (Vía ShapePath con Arcos)
                Shape {
                    anchors.fill: parent
                    visible: root.radiusIndependent
                    layer.enabled: true
                    layer.smooth: true
                    layer.samples: 4
                    smooth: true
                    asynchronous: false

                    ShapePath {
                        fillColor: root.isMask ? "transparent" : root.effectiveFillColor
                        strokeColor: (!root.isMask && root.objStrokeEnabled) ? root.objStrokeColor : "transparent"
                        strokeWidth: (!root.isMask && root.objStrokeEnabled) ? root.objStrokeWidth : 0

                        // Esquina Superior Izquierda
                        startX: root.radiusTopLeft; startY: 0

                        // Borde Superior hacia Superior Derecha
                        PathLine { x: shapeContainer.width - root.radiusTopRight; y: 0 }
                        PathArc {
                            x: shapeContainer.width; y: root.radiusTopRight
                            radiusX: root.radiusTopRight; radiusY: root.radiusTopRight
                        }

                        // Borde Derecho hacia Inferior Derecha
                        PathLine { x: shapeContainer.width; y: shapeContainer.height - root.radiusBottomRight }
                        PathArc {
                            x: shapeContainer.width - root.radiusBottomRight; y: shapeContainer.height
                            radiusX: root.radiusBottomRight; radiusY: root.radiusBottomRight
                        }

                        // Borde Inferior hacia Inferior Izquierda
                        PathLine { x: root.radiusBottomLeft; y: shapeContainer.height }
                        PathArc {
                            x: 0; y: shapeContainer.height - root.radiusBottomLeft
                            radiusX: root.radiusBottomLeft; radiusY: root.radiusBottomLeft
                        }

                        // Borde Izquierdo hacia Superior Izquierda
                        PathLine { x: 0; y: root.radiusTopLeft }
                        PathArc {
                            x: root.radiusTopLeft; y: 0
                            radiusX: root.radiusTopLeft; radiusY: root.radiusTopLeft
                        }
                    }
                }
            }

            // ── B. CÍRCULO / ELIPSE / ARCO VECTORIAL ──
            Shape {
                id: mainCircleShape
                anchors.fill: parent
                visible: root.shapeType === "circle"
                layer.enabled: true
                layer.smooth: true
                layer.samples: 4
                smooth: true

                readonly property real sw: (!root.isMask && root.objStrokeEnabled) ? root.objStrokeWidth : 0

                ShapePath {
                    fillColor: root.isMask ? "transparent" : root.effectiveFillColor
                    strokeColor: (!root.isMask && root.objStrokeEnabled) ? root.objStrokeColor : "transparent"
                    strokeWidth: (!root.isMask && root.objStrokeEnabled) ? root.objStrokeWidth : 0
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin

                    PathSvg {
                        path: ShapeGeometryUtils.getCircleArcSvg(mainCircleShape.width, mainCircleShape.height, root.circleStart, root.circleSweep, root.circleRatio, mainCircleShape.sw)
                    }
                }
            }

            // ── C. POLÍGONO / TRIÁNGULO VECTORIAL ──
            Shape {
                id: mainTriShape
                anchors.fill: parent
                visible: root.shapeType === "triangle" || root.shapeType === "polygon"
                layer.enabled: true
                layer.smooth: true
                layer.samples: 4
                smooth: true

                readonly property real sw: (!root.isMask && root.objStrokeEnabled) ? root.objStrokeWidth : 0

                ShapePath {
                    fillColor: root.isMask ? "transparent" : root.effectiveFillColor
                    strokeColor: (!root.isMask && root.objStrokeEnabled) ? root.objStrokeColor : "transparent"
                    strokeWidth: (!root.isMask && root.objStrokeEnabled) ? root.objStrokeWidth : 0
                    joinStyle: ShapePath.RoundJoin
                    capStyle: ShapePath.RoundCap

                    PathSvg {
                        path: ShapeGeometryUtils.getPolygonSvg(mainTriShape.width, mainTriShape.height, root.polygonSides, root.polygonRadius, mainTriShape.sw)
                    }
                }
            }

            // ── D. ESTRELLA VECTORIAL ──
            Shape {
                id: mainStarShape
                anchors.fill: parent
                visible: root.shapeType === "star"
                layer.enabled: true
                layer.smooth: true
                layer.samples: 4
                smooth: true

                readonly property real sw: (!root.isMask && root.objStrokeEnabled) ? root.objStrokeWidth : 0

                ShapePath {
                    fillColor: root.isMask ? "transparent" : root.effectiveFillColor
                    strokeColor: (!root.isMask && root.objStrokeEnabled) ? root.objStrokeColor : "transparent"
                    strokeWidth: (!root.isMask && root.objStrokeEnabled) ? root.objStrokeWidth : 0
                    joinStyle: ShapePath.RoundJoin
                    capStyle: ShapePath.RoundCap

                    PathSvg {
                        path: ShapeGeometryUtils.getStarSvg(mainStarShape.width, mainStarShape.height, root.starPoints, root.starRatio, root.starRadius, mainStarShape.sw)
                    }
                }
            }

            // Indicador sutil de contorno para máscaras en Modo Edición cuando no están seleccionadas (sin relleno para no desteñir capas inferiores)
            Rectangle {
                anchors.fill: parent
                visible: root.isMask && root.isEditMode && !root.isSelected && root.stateRef && root.stateRef.hudVisible
                color: "transparent"
                border.width: 1
                border.color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.40)
                radius: root.shapeType === "rectangle" ? (!root.radiusIndependent ? root.radiusUniform : 0) : (root.isCircle ? width / 2 : 0)
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 3. ÁREA TÁCTIL LOCAL DE SELECCIÓN (Con Hover y Drill-Down Estilo Figma)
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        id: shapeTouchArea
        x: Math.round(root.objPosX - root.contentW / 2)
        y: Math.round(root.objPosY - root.contentH / 2)
        width: root.contentW
        height: root.contentH
        rotation: root.objRotation
        transformOrigin: Item.Center

        transform: PerspectiveTransform {
            originX: shapeTouchArea.width / 2
            originY: shapeTouchArea.height / 2
            perspX: root.objPerspX
            perspY: root.objPerspY
            focalDistance: root.objPerspDist
        }

        readonly property bool isSelected: (root.stateRef && root.shapeData && root.shapeData.id) ? root.stateRef.isObjectSelected(root.shapeData.id) : false

        // Contorno sutil al pasar el cursor (Hover Figma Style)
        Rectangle {
            anchors.fill: parent
            color: "transparent"
            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
            border.width: 1
            radius: 4
            visible: shapeMA.containsMouse && !shapeTouchArea.isSelected && root.isEditMode && root.stateRef && root.stateRef.hudVisible
        }

        // Etiqueta flotante con el nombre de la capa
        Rectangle {
            visible: shapeMA.containsMouse && !shapeTouchArea.isSelected && root.isEditMode && root.stateRef && root.stateRef.hudVisible
            anchors.bottom: parent.top
            anchors.bottomMargin: 4
            anchors.left: parent.left
            height: 18
            implicitWidth: shapeNameTxt.implicitWidth + 10
            radius: 4
            color: Theme.accent

            Text {
                id: shapeNameTxt
                anchors.centerIn: parent
                text: (root.shapeData && root.shapeData.name) ? root.shapeData.name : "Forma"
                color: Theme.surface
                font { family: Theme.fontFamily; pixelSize: 9; bold: true }
            }
        }

        MouseArea {
            id: shapeMA
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            enabled: root.shapeData !== null && root.stateRef && root.stateRef.hudVisible && !root.isEffectivelyLocked && !(root.stateRef && root.stateRef.spacePressed)
            cursorShape: Qt.PointingHandCursor
            onPressed: mouse => {
                if (root.screen && root.stateRef) {
                    root.stateRef.setActiveScreenDirectly(root.screen)
                }
                if (root.shapeData) {
                    if (mouse.button === Qt.RightButton) {
                        if (!root.stateRef.isObjectSelected(root.shapeData.id)) {
                            root.stateRef.selectObject(root.shapeData.id, false)
                        }
                        var gPos = mapToItem(null, mouse.x, mouse.y)
                        root.stateRef.showContextMenu(gPos.x, gPos.y, root.shapeData.id)
                        mouse.accepted = true
                        return
                    }
                    var isMulti = !!((mouse.modifiers & Qt.ShiftModifier) || (root.stateRef && root.stateRef.shiftPressed))
                    if (!isMulti && root.shapeData.groupId && (!root.stateRef.selectedObjectId || (root.stateRef.selectedObjectId !== root.shapeData.groupId && root.stateRef.selectedObjectId !== root.shapeData.id))) {
                        root.stateRef.selectObject(root.shapeData.groupId, false)
                    } else {
                        root.stateRef.selectObject(root.shapeData.id, isMulti)
                    }
                    root.stateRef.requestEditorFocus()
                }
                mouse.accepted = true
            }
            onDoubleClicked: mouse => {
                if (root.shapeData && root.stateRef) {
                    root.stateRef.selectObject(root.shapeData.id, false)
                }
                mouse.accepted = true
            }
            onPositionChanged: {
                if (root.stateRef && root.stateRef.altPressed) {
                    root.stateRef.computeAltMeasure(root.shapeData.id, root.screenWidth, root.screenHeight)
                }
            }
            onExited: {
                if (root.stateRef) {
                    root.stateRef.clearAltMeasure()
                }
            }
        }
    }
}
