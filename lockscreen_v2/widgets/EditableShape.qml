import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import quickshell 1.0
import ".."

Item {
    id: root
    anchors.fill: parent
    width: root.screenWidth
    height: root.screenHeight

    property var shapeData: null
    property var stateRef: null
    property var wallpaperItem: null
    property string wallpaperPath: ""
    property real screenWidth: 1920
    property real screenHeight: 1080

    // Parallax del fondo de pantalla
    property real wallpaperParallaxX: 0
    property real wallpaperParallaxY: 0
    property real wallpaperZoomFactor: 1.0
    property var lowerObjects: []

    readonly property var effectiveData: shapeData ? shapeData : root.stateRef
    readonly property bool isMask: effectiveData ? (effectiveData.isMask ?? false) : false
    readonly property string maskTargetId: effectiveData ? (effectiveData.maskTargetId ?? "") : ""

    // ── Propiedades de Forma ──
    readonly property string shapeType: effectiveData ? (effectiveData.shapeType ?? "rectangle") : "rectangle"
    readonly property bool isCircle: shapeType === "circle"
    readonly property real radiusUniform: effectiveData ? (effectiveData.radiusUniform ?? 16.0) : 16.0
    readonly property bool radiusIndependent: effectiveData ? (effectiveData.radiusIndependent ?? false) : false
    readonly property real radiusTopLeft: effectiveData ? (effectiveData.radiusTopLeft ?? (effectiveData.radiusUniform ?? 16.0)) : 16.0
    readonly property real radiusTopRight: effectiveData ? (effectiveData.radiusTopRight ?? (effectiveData.radiusUniform ?? 16.0)) : 16.0
    readonly property real radiusBottomRight: effectiveData ? (effectiveData.radiusBottomRight ?? (effectiveData.radiusUniform ?? 16.0)) : 16.0
    readonly property real radiusBottomLeft: effectiveData ? (effectiveData.radiusBottomLeft ?? (effectiveData.radiusUniform ?? 16.0)) : 16.0

    // ── Dimensiones y Transformación ──
    readonly property real baseW: effectiveData ? (effectiveData.baseWidth ?? 240) : 240
    readonly property real baseH: effectiveData ? (effectiveData.baseHeight ?? 160) : 160
    readonly property real objScaleX: effectiveData ? (effectiveData.scaleX ?? 1.0) : 1.0
    readonly property real objScaleY: effectiveData ? (effectiveData.scaleY ?? 1.0) : 1.0
    readonly property real objUniformScale: effectiveData ? (effectiveData.uniformScale ?? 1.0) : 1.0
    readonly property real objRotation: effectiveData ? (effectiveData.rotation ?? 0.0) : 0.0
    readonly property real objOpacity: effectiveData ? (effectiveData.elementOpacity ?? 1.0) : 1.0

    // ── Posición con Parallax Desacoplable durante la Edición ──
    readonly property bool parallaxFollow: effectiveData ? (effectiveData.parallaxFollow ?? false) : false
    readonly property real parallaxFactor: effectiveData ? (effectiveData.parallaxFactor ?? 1.0) : 1.0
    // Controlled by LockSurface.effectiveParallaxEnabled — gates both scale and
    // position simultaneously so zoom + displacement animate in parallel
    property bool parallaxEnabled: true

    readonly property bool isParallaxActive: parallaxFollow && parallaxEnabled && root.stateRef && !root.stateRef.isInteracting
    readonly property real targetParallaxScale: isParallaxActive ? (1.0 + (root.wallpaperZoomFactor - 1.0) * root.parallaxFactor) : 1.0
    property real effectiveParallaxScale: 1.0
    Binding { target: root; property: "effectiveParallaxScale"; value: root.targetParallaxScale }
    Behavior on effectiveParallaxScale {
        enabled: !root.isParallaxActive && Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
    }

    readonly property real contentW: Math.max(10, baseW * objScaleX * objUniformScale * effectiveParallaxScale)
    readonly property real contentH: Math.max(10, baseH * objScaleY * objUniformScale * effectiveParallaxScale)

    readonly property bool isSelected: root.shapeData ? (root.stateRef && root.stateRef.selectedObjectId === root.shapeData.id) : true

    onIsSelectedChanged: {
        if (root.isSelected && root.stateRef) {
            root.stateRef.activeContentWidth = root.baseW
            root.stateRef.activeContentHeight = root.baseH
        }
    }
    onContentWChanged: {
        if (root.isSelected && root.stateRef) {
            root.stateRef.activeContentWidth = root.baseW
        }
    }
    onContentHChanged: {
        if (root.isSelected && root.stateRef) {
            root.stateRef.activeContentHeight = root.baseH
        }
    }
    Component.onCompleted: {
        if (root.isSelected && root.stateRef) {
            root.stateRef.activeContentWidth = root.baseW
            root.stateRef.activeContentHeight = root.baseH
        }
    }

    readonly property real basePosX: effectiveData ? ((effectiveData.posX_ratio ?? 0.5) * root.screenWidth) : root.screenWidth / 2
    readonly property real basePosY: effectiveData ? ((effectiveData.posY_ratio ?? 0.5) * root.screenHeight) : root.screenHeight / 2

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

    // Behavior solo activo cuando parallax está APAGADO:
    //   - ON  → tracking en tiempo real sin lag (el wallpaper ya provee su propia animación)
    //   - OFF → anima suavemente de vuelta a neutral
    Behavior on effectiveParallaxX {
        enabled: !root.isParallaxActive && Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
    }
    Behavior on effectiveParallaxY {
        enabled: !root.isParallaxActive && Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
    }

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

    readonly property bool objStrokeEnabled: effectiveData ? (effectiveData.strokeEnabled ?? false) : false
    readonly property real objStrokeWidth: effectiveData ? (effectiveData.strokeWidth ?? 1.5) : 1.5
    readonly property color objStrokeColor: {
        if (!effectiveData) return Theme.accent
        if (effectiveData.isCustomStrokeColor) {
            return Qt.hsva(effectiveData.customStrokeHue ?? 0, effectiveData.customStrokeSat ?? 0, effectiveData.customStrokeVal ?? 1, 1.0)
        }
        return ColorUtils.resolveColor(effectiveData.strokeColorChoice ?? "accent")
    }

    // ── Sombra Proyectada ──
    readonly property bool objShadowEnabled: effectiveData ? (effectiveData.shadowEnabled ?? false) : false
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
    readonly property bool objBlurEnabled: effectiveData ? (effectiveData.blurEnabled ?? false) : false
    readonly property real objBlurAmount: effectiveData ? (effectiveData.blurAmount ?? 0.85) : 0.85
    readonly property real objBlurMax: effectiveData ? (effectiveData.blurMax ?? 48.0) : 48.0
    readonly property real objGlassTintOpacity: effectiveData ? (effectiveData.glassTintOpacity ?? 0.35) : 0.35

    visible: effectiveData ? (effectiveData.visible !== false) : true

    // ─────────────────────────────────────────────────────────────────────────
    // 1. CAPA DE SOMBRA EXTERIOR
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        anchors.fill: parent
        visible: root.objShadowEnabled

        Item {
            id: shadowInnerContainer
            x: Math.round(root.objPosX + root.objShadowOffsetX - root.contentW / 2)
            y: Math.round(root.objPosY + root.objShadowOffsetY - root.contentH / 2)
            width: root.contentW
            height: root.contentH
            rotation: root.objRotation
            opacity: root.objOpacity
            transformOrigin: Item.Center

            // Sombra para Rectángulo (Radio Unificado)
            Rectangle {
                anchors.fill: parent
                visible: root.shapeType === "rectangle" && !root.radiusIndependent
                color: root.objShadowColor
                radius: root.radiusUniform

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

            // Sombra para Círculo / Elipse
            Shape {
                id: shadowCircleShape
                anchors.fill: parent
                visible: root.shapeType === "circle"
                layer.enabled: root.objShadowBlur > 0.0
                layer.effect: MultiEffect {
                    blurEnabled: root.objShadowBlur > 0.0
                    blur: root.objShadowBlur
                    blurMax: 48.0
                }
                ShapePath {
                    fillColor: root.objShadowColor
                    strokeColor: "transparent"
                    strokeWidth: 0
                    startX: shadowCircleShape.width / 2
                    startY: 0
                    PathArc {
                        x: shadowCircleShape.width / 2
                        y: shadowCircleShape.height
                        radiusX: shadowCircleShape.width / 2
                        radiusY: shadowCircleShape.height / 2
                        direction: PathArc.Clockwise
                    }
                    PathArc {
                        x: shadowCircleShape.width / 2
                        y: 0
                        radiusX: shadowCircleShape.width / 2
                        radiusY: shadowCircleShape.height / 2
                        direction: PathArc.Clockwise
                    }
                }
            }

            // Sombra para Triángulo
            Shape {
                id: shadowTriShape
                anchors.fill: parent
                visible: root.shapeType === "triangle"
                layer.enabled: root.objShadowBlur > 0.0
                layer.effect: MultiEffect {
                    blurEnabled: root.objShadowBlur > 0.0
                    blur: root.objShadowBlur
                    blurMax: 48.0
                }
                ShapePath {
                    fillColor: root.objShadowColor
                    strokeColor: "transparent"
                    startX: shadowTriShape.width / 2; startY: 0
                    PathLine { x: shadowTriShape.width; y: shadowTriShape.height }
                    PathLine { x: 0; y: shadowTriShape.height }
                    PathLine { x: shadowTriShape.width / 2; y: 0 }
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
        blurEnabled: root.objBlurEnabled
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

            // Máscara para Círculo / Elipse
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
                    startX: maskCircleShape.width / 2
                    startY: 0
                    PathArc {
                        x: maskCircleShape.width / 2
                        y: maskCircleShape.height
                        radiusX: maskCircleShape.width / 2
                        radiusY: maskCircleShape.height / 2
                        direction: PathArc.Clockwise
                    }
                    PathArc {
                        x: maskCircleShape.width / 2
                        y: 0
                        radiusX: maskCircleShape.width / 2
                        radiusY: maskCircleShape.height / 2
                        direction: PathArc.Clockwise
                    }
                }
            }

            Shape {
                id: maskTriShape
                anchors.fill: parent
                visible: root.shapeType === "triangle"
                ShapePath {
                    fillColor: "#ffffff"
                    strokeColor: "transparent"
                    startX: maskTriShape.width / 2; startY: 0
                    PathLine { x: maskTriShape.width; y: maskTriShape.height }
                    PathLine { x: 0; y: maskTriShape.height }
                    PathLine { x: maskTriShape.width / 2; y: 0 }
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
    // 1.8. CAPA DE MÁSCARA DE PROFUNDIDAD (RECORTA WALLPAPER + CAPAS INFERIORES)
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        id: maskCutoutSourceItem
        anchors.fill: parent
        width: root.screenWidth
        height: root.screenHeight
        visible: false
        layer.enabled: true
        layer.smooth: true
        clip: true

        Image {
            source: root.wallpaperPath
            fillMode: Image.PreserveAspectCrop
            smooth: true
            x: root.wallpaperItem ? root.wallpaperItem.x : 0
            y: root.wallpaperItem ? root.wallpaperItem.y : 0
            width: root.wallpaperItem ? root.wallpaperItem.width : root.screenWidth
            height: root.wallpaperItem ? root.wallpaperItem.height : root.screenHeight
            sourceSize: root.wallpaperItem ? root.wallpaperItem.sourceSize : Qt.size(Math.ceil(root.screenWidth * 1.15), Math.ceil(root.screenHeight * 1.15))
        }

        Repeater {
            model: root.lowerObjects
            delegate: Item {
                id: lowerDelegate
                required property var modelData
                anchors.fill: parent
                width: root.screenWidth
                height: root.screenHeight
                Loader {
                    anchors.fill: parent
                    active: root.isMask && lowerDelegate.modelData !== null
                    source: lowerDelegate.modelData ? (lowerDelegate.modelData.type === "shape" ? Qt.resolvedUrl("EditableShape.qml") : Qt.resolvedUrl("EditableClock.qml")) : ""
                    onLoaded: {
                        if (lowerDelegate.modelData.type === "shape") {
                            item.shapeData = lowerDelegate.modelData
                        } else {
                            item.clockData = lowerDelegate.modelData
                        }
                        item.stateRef = root.stateRef
                        item.wallpaperItem = root.wallpaperItem
                        item.wallpaperPath = root.wallpaperPath
                        item.screenWidth = root.screenWidth
                        item.screenHeight = root.screenHeight
                        item.wallpaperParallaxX = root.wallpaperParallaxX
                        item.wallpaperParallaxY = root.wallpaperParallaxY
                        item.wallpaperZoomFactor = root.wallpaperZoomFactor
                        item.parallaxEnabled = root.parallaxEnabled
                    }
                }
            }
        }
    }

    MultiEffect {
        id: maskCutoutEffect
        anchors.fill: parent
        width: root.screenWidth
        height: root.screenHeight
        visible: root.isMask && (root.wallpaperPath !== "" || root.wallpaperItem !== null)
        source: maskCutoutSourceItem
        maskSource: shapeStencilMask
        maskEnabled: true
        opacity: root.objOpacity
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
                    border.color: root.objStrokeEnabled ? root.objStrokeColor : "transparent"
                    border.width: root.objStrokeEnabled ? root.objStrokeWidth : 0
                }

                // Modo Radio Independiente por Esquina (Vía ShapePath con Arcos)
                Shape {
                    anchors.fill: parent
                    visible: root.radiusIndependent
                    layer.enabled: true
                    layer.smooth: true

                    ShapePath {
                        fillColor: root.isMask ? "transparent" : root.effectiveFillColor
                        strokeColor: root.objStrokeEnabled ? root.objStrokeColor : "transparent"
                        strokeWidth: root.objStrokeEnabled ? root.objStrokeWidth : 0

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

            // ── B. CÍRCULO / ELIPSE VECTORIAL ──
            Shape {
                id: mainCircleShape
                anchors.fill: parent
                visible: root.shapeType === "circle"
                layer.enabled: true
                layer.smooth: true

                readonly property real sw: root.objStrokeEnabled ? root.objStrokeWidth : 0
                readonly property real rx: Math.max(0.5, (mainCircleShape.width - sw) / 2.0)
                readonly property real ry: Math.max(0.5, (mainCircleShape.height - sw) / 2.0)
                readonly property real cx: mainCircleShape.width / 2.0
                readonly property real cy: mainCircleShape.height / 2.0

                ShapePath {
                    fillColor: root.isMask ? "transparent" : root.effectiveFillColor
                    strokeColor: root.objStrokeEnabled ? root.objStrokeColor : "transparent"
                    strokeWidth: root.objStrokeEnabled ? root.objStrokeWidth : 0

                    startX: mainCircleShape.cx
                    startY: mainCircleShape.cy - mainCircleShape.ry
                    PathArc {
                        x: mainCircleShape.cx
                        y: mainCircleShape.cy + mainCircleShape.ry
                        radiusX: mainCircleShape.rx
                        radiusY: mainCircleShape.ry
                        direction: PathArc.Clockwise
                    }
                    PathArc {
                        x: mainCircleShape.cx
                        y: mainCircleShape.cy - mainCircleShape.ry
                        radiusX: mainCircleShape.rx
                        radiusY: mainCircleShape.ry
                        direction: PathArc.Clockwise
                    }
                }
            }

            // ── C. TRIÁNGULO VECTORIAL ──
            Shape {
                id: mainTriShape
                anchors.fill: parent
                visible: root.shapeType === "triangle"
                layer.enabled: true
                layer.smooth: true

                ShapePath {
                    fillColor: root.isMask ? "transparent" : root.effectiveFillColor
                    strokeColor: root.objStrokeEnabled ? root.objStrokeColor : "transparent"
                    strokeWidth: root.objStrokeEnabled ? root.objStrokeWidth : 0
                    joinStyle: ShapePath.RoundJoin
                    capStyle: ShapePath.RoundCap

                    startX: mainTriShape.width / 2; startY: 0
                    PathLine { x: mainTriShape.width; y: mainTriShape.height }
                    PathLine { x: 0; y: mainTriShape.height }
                    PathLine { x: mainTriShape.width / 2; y: 0 }
                }
            }

            // Indicador sutil para máscaras en Modo Edición cuando no están seleccionadas
            Rectangle {
                anchors.fill: parent
                visible: root.isMask && !root.isSelected && root.stateRef && root.stateRef.hudVisible
                color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.08)
                border.color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.5)
                border.width: 1
                radius: root.shapeType === "rectangle" ? (!root.radiusIndependent ? root.radiusUniform : 0) : (root.isCircle ? width / 2 : 0)
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 3. ÁREA TÁCTIL LOCAL DE SELECCIÓN
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        x: Math.round(root.objPosX - root.contentW / 2)
        y: Math.round(root.objPosY - root.contentH / 2)
        width: root.contentW
        height: root.contentH
        rotation: root.objRotation
        transformOrigin: Item.Center

        MouseArea {
            anchors.fill: parent
            enabled: root.shapeData !== null && root.stateRef.hudVisible && !root.shapeData.locked
            cursorShape: Qt.PointingHandCursor
            onPressed: mouse => {
                if (root.shapeData) {
                    root.stateRef.selectObject(root.shapeData.id)
                }
                mouse.accepted = false
            }
        }
    }
}
