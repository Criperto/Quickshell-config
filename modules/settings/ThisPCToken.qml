// ThisPCToken.qml — Ícono SVG puro sobre la mesa 2.5D.
// Sin fondos de tarjeta ni textos estáticos. Arrastrable con clic izquierdo dentro del trapecio,
// rotable en 360° con clic derecho sostenido, y tooltip fijable con clic izquierdo.
// Cuenta con perspectiva 2.5D calibrada para apoyarse sobre el plano de la mesa con sombra física.

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import quickshell 1.0
import "../lockscreen/widgets"

Item {
    id: root

    property string tokenIcon: "settings.svg"
    property string tokenTitle: ""
    property string tokenSubtitle: ""
    property var    tokenRows: [] // [{ label, value }]

    // Coordenadas normalizadas sobre la superficie del trapecio (0.0 a 1.0)
    property real normU: 0.5
    property real normV: 0.5
    property real targetRot: 0
    property int  tokenIndex: 0
    property bool tossTrigger: false
    property bool tossFinished: false

    // Referencias a la geometría y límites de la mesa
    property var  deskLeftFn: null
    property var  deskRightFn: null
    property real deskTopY: 0
    property real deskBotY: 0
    property real tokenSize: 60
    property color deskColor: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation * 0.85), Math.min(1, Theme.surface.hsvValue + 0.08), 1.0)

    // Hitbox de obstáculo central (teclado de la laptop o pedestal del monitor)
    property bool hasObstacle: false
    property real obsTopY: 0
    property real obsBotY: 0
    property real obsMargin: 6
    property var  obsLeftFn: null
    property var  obsRightFn: null

    property bool isHovered: dragArea.containsMouse
    property bool isDragging: dragArea.drag.active
    property bool isRotating: false
    property bool pinned: false
    property string tokenId: ""
    property var contextMenu: null
    signal togglePin()

    // ── Estado de física y lanzamiento interactivo ──────────────────────────
    property real vx: 0
    property real vy: 0
    property real vRot: 0
    property bool isPhysicsMoving: false
    signal requestPhysics()

    // ── Estado de resortera y súper-rebote ──────────────────────────────────
    property int  slingshotBounces: 0
    property real slingshotPullDist: 0
    property real slingshotPullX: 0
    property real slingshotPullY: 0
    property real slingshotAnchorX: 0
    property real slingshotAnchorY: 0
    readonly property bool isSlingshotActive: isDragging && slingshotPullDist > 6
    property bool isEnteringDesk: false

    // Sincroniza normU y normV a la posición actual de reposo tras lanzamiento o arrastre
    function updateNormalizedPos() {
        if (root.deskTopY && root.deskBotY && root.deskBotY > root.deskTopY) {
            var minY = root.deskTopY + Math.max(10, Math.round((root.deskBotY - root.deskTopY) * 0.08))
            var maxY = root.deskBotY - root.height - Math.max(8, Math.round((root.deskBotY - root.deskTopY) * 0.06))
            if (maxY > minY) {
                root.normV = Math.max(0.02, Math.min(0.98, (root.y - minY) / (maxY - minY)))
            }
        }
        if (root.deskLeftFn && root.deskRightFn) {
            var curMinX = Math.round(root.deskLeftFn(root.y) + 10)
            var curMaxX = Math.round(root.deskRightFn(root.y) - root.width - 10)
            if (curMaxX > curMinX) {
                root.normU = Math.max(0.02, Math.min(0.98, (root.x - curMinX) / (curMaxX - curMinX)))
            }
        }
    }

    // Rotación del ícono sobre el plano de la mesa
    property real tokenRotation: 0

    // Estado interno para rotación con clic derecho
    property real _rotStartAngle: 0
    property real _mouseStartAngle: 0

    // Escala natural por profundidad Z (los objetos más al fondo son ligeramente más pequeños)
    readonly property real depthScale: {
        if (!deskTopY || !deskBotY || deskBotY <= deskTopY) return 1.0
        var t = Math.max(0, Math.min(1, (root.y - root.deskTopY) / (root.deskBotY - root.deskTopY)))
        return 0.88 + 0.18 * t
    }

    width: tokenSize
    height: tokenSize

    // ── Función de Confinamiento y Colisión con Hitbox de la Laptop ─────────
    function clampPosition(px, py) {
        // 1. Clamping vertical dentro del trapecio de la mesa
        if (deskTopY && deskBotY && deskBotY > deskTopY) {
            var minY = Math.round(deskTopY + Math.max(10, (deskBotY - deskTopY) * 0.08))
            var maxY = Math.round(deskBotY - root.height - Math.max(8, (deskBotY - deskTopY) * 0.06))
            if (py < minY) py = minY
            else if (py > maxY) py = maxY
        }

        // 2. Colisión física con la hitbox del teclado / estación central
        if (hasObstacle && obsLeftFn && obsRightFn && obsBotY > obsTopY) {
            var obsB = obsBotY + obsMargin
            var obsT = obsTopY - obsMargin

            // Verificar si el token entra en el rango vertical del obstáculo
            if (py < obsB && (py + root.height) > obsT) {
                var checkY = Math.max(obsTopY, Math.min(obsBotY, py + root.height * 0.5))
                var obsL = obsLeftFn(checkY) - obsMargin
                var obsR = obsRightFn(checkY) + obsMargin

                // Verificar superposición horizontal con el chasis/teclado
                if ((px + root.width) > obsL && px < obsR) {
                    var overlapL = (px + root.width) - obsL
                    var overlapR = obsR - px
                    var overlapB = obsB - py

                    var minOv = Math.min(overlapL, overlapR, overlapB)
                    if (minOv === overlapB) {
                        py = Math.round(obsB)
                    } else if (minOv === overlapL) {
                        px = Math.round(obsL - root.width)
                    } else {
                        px = Math.round(obsR)
                    }
                }
            }
        }

        // 3. Clamping horizontal estricto dentro de los bordes laterales del trapecio de la mesa
        if (deskLeftFn && deskRightFn) {
            var curMinX = Math.round(deskLeftFn(py) + 10)
            var curMaxX = Math.round(deskRightFn(py) - root.width - 10)
            if (curMaxX > curMinX) {
                if (px < curMinX) px = curMinX
                else if (px > curMaxX) px = curMaxX
            }
        }

        return { x: px, y: py }
    }

    // Coordenadas calculadas paramétricamente dentro del trapecio (respetando la hitbox del teclado)
    readonly property real rawCalculatedY: {
        if (!deskTopY || !deskBotY || deskBotY <= deskTopY) return 0
        var minY = deskTopY + Math.max(10, Math.round((deskBotY - deskTopY) * 0.08))
        var maxY = deskBotY - root.height - Math.max(8, Math.round((deskBotY - deskTopY) * 0.06))
        if (maxY < minY) maxY = minY
        return Math.round(minY + Math.max(0, Math.min(1, normV)) * (maxY - minY))
    }

    readonly property real rawCalculatedX: {
        if (!deskLeftFn || !deskRightFn) return 0
        var curY = rawCalculatedY
        var minX = Math.round(deskLeftFn(curY) + 10)
        var maxX = Math.round(deskRightFn(curY) - root.width - 10)
        if (maxX < minX) maxX = minX
        return Math.round(minX + Math.max(0, Math.min(1, normU)) * (maxX - minX))
    }

    readonly property var clampedTarget: root.clampPosition(rawCalculatedX, rawCalculatedY)
    readonly property real calculatedX: clampedTarget.x
    readonly property real calculatedY: clampedTarget.y

    // Sincronización ante redimensionamiento de ventana (invocada exclusivamente desde el desk al cambiar tamaño)
    function syncPositionToDesk() {
        if (!tossFinished || isDragging || isPhysicsMoving) return
        root.x = calculatedX
        root.y = calculatedY
    }

    // ESTADO INICIAL OCULTO: Evita flash en (0, 0) antes de la animación
    visible: root.opacity > 0.001
    opacity: 0.0
    x: root.parent ? Math.round((root.parent.width - root.width) / 2) : 200
    y: root.parent ? Math.round(root.parent.height + 60) : 600
    scale: 0.35
    z: pinned ? 10000
       : ((isDragging || isRotating) ? 4000
       : (isPhysicsMoving ? 3500
       : (isHovered ? 3000
       : (10 + Math.round(root.y)))))

    // ── Lanzamiento Físico Procedural ───────────────────────────────────────
    function launch(startX, startY, initVx, initVy, initVRot) {
        root.x = startX
        root.y = startY
        root.vx = initVx
        root.vy = initVy
        root.vRot = initVRot
        root.isEnteringDesk = true
        root.isPhysicsMoving = true
        root.tossFinished = true
        root.opacity = 0.0
        root.scale = 0.35
        entranceAnim.restart()
    }

    // Animación de escala y opacidad durante el vuelo inicial
    ParallelAnimation {
        id: entranceAnim
        NumberAnimation {
            target: root
            property: "scale"
            from: 0.35
            to: 1.0
            duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 320 : 0
            easing.type: Easing.OutBack
            easing.overshoot: 1.25
        }
        NumberAnimation {
            target: root
            property: "opacity"
            from: 0.0
            to: 1.0
            duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 220 : 0
            easing.type: Easing.OutQuad
        }
    }

    // ── Sombra de contacto elíptica en la mesa ──────────────────────────────
    // Ancla visualmente el ícono a la madera/superficie de la mesa
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: -2
        width: parent.width * 0.72
        height: Math.max(5, Math.round(parent.height * 0.16))
        radius: height / 2
        color: Qt.rgba(0, 0, 0, (root.isDragging || root.isRotating) ? 0.20 : 0.42)
        layer.enabled: true
        layer.effect: MultiEffect {
            blurEnabled: true
            blur: 0.65
        }
        scale: (root.isDragging || root.isRotating) ? 0.75 : 1.0
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 120 }
        }
    }

    // ── Contenedor del Ícono SVG con Perspectiva 2.5D Calibrada ──────────────
    Item {
        id: iconHolder
        anchors.fill: parent
        rotation: root.tokenRotation
        transformOrigin: Item.Center

        // Inclinación suave de 18° para apoyarse en el plano sin aplastar groseramente los SVG
        transform: PerspectiveTransform {
            originX: iconHolder.width / 2
            originY: iconHolder.height / 2
            perspX: 0.0
            perspY: 18.0
            focalDistance: 800.0
        }

        // Relleno interior sólido con el color de la mesa (oculta tokens por debajo)
        Image {
            id: iconFillImg
            anchors.fill: parent
            source: root.tokenIcon ? root.tokenIcon.replace(/\.svg$/, "_fill.svg") : ""
            sourceSize: Qt.size(Math.round(parent.width * 2), Math.round(parent.height * 2))
            fillMode: Image.PreserveAspectFit
            visible: status === Image.Ready

            layer.enabled: true
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: root.deskColor
            }

            scale: ((root.isDragging || root.isRotating) ? 1.15 : (root.isHovered ? 1.08 : 1.0)) * root.depthScale
            Behavior on scale {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 120; easing.type: Easing.OutQuad }
            }
        }

        // Líneas SVG del ícono en primer plano
        Image {
            id: iconImg
            anchors.fill: parent
            source: root.tokenIcon
            sourceSize: Qt.size(Math.round(parent.width * 2), Math.round(parent.height * 2))
            fillMode: Image.PreserveAspectFit

            layer.enabled: true
            layer.effect: MultiEffect {
                colorization: 1
                colorizationColor: (root.isHovered || root.pinned || root.isDragging || root.isRotating)
                    ? Theme.accent
                    : Theme.text

                shadowEnabled: true
                shadowBlur: (root.isDragging || root.isRotating) ? 0.75 : (root.isHovered ? 0.55 : 0.35)
                shadowVerticalOffset: (root.isDragging || root.isRotating) ? 6 : 2
                shadowHorizontalOffset: 0
                shadowColor: Qt.rgba(0, 0, 0, (root.isDragging || root.isRotating) ? 0.6 : 0.35)
            }

            scale: ((root.isDragging || root.isRotating) ? 1.15 : (root.isHovered ? 1.08 : 1.0)) * root.depthScale
            Behavior on scale {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 120; easing.type: Easing.OutQuad }
            }
        }
    }

    // ── Área interactiva: Clic Izquierdo (Mover/Pin) y Clic Derecho (Rotar) ─
    MouseArea {
        id: dragArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        cursorShape: root.isRotating
            ? Qt.SizeAllCursor
            : (drag.active ? Qt.ClosedHandCursor : Qt.PointingHandCursor)

        drag.target: (pressedButtons & Qt.LeftButton) ? root : null
        drag.axis: Drag.XAndYAxis
        drag.minimumY: -150
        drag.maximumY: root.parent ? root.parent.height + 150 : 1500
        drag.minimumX: -150
        drag.maximumX: root.parent ? root.parent.width + 150 : 2000

        property real _lastDragX: 0
        property real _lastDragY: 0
        property double _lastDragTime: 0
        property real _smoothVx: 0
        property real _smoothVy: 0

        onPressed: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                root.isRotating = true
                root._rotStartAngle = root.tokenRotation
                var cx = root.width / 2
                var cy = root.height / 2
                root._mouseStartAngle = Math.atan2(mouse.y - cy, mouse.x - cx) * 180 / Math.PI
            } else if (mouse.button === Qt.LeftButton) {
                // Atrapa el token si estaba en movimiento
                root.isPhysicsMoving = false
                root.isEnteringDesk = false
                root.vx = 0
                root.vy = 0
                root.vRot = 0
                root.slingshotPullDist = 0
                root.slingshotPullX = 0
                root.slingshotPullY = 0
                _lastDragX = root.x
                _lastDragY = root.y
                _lastDragTime = Date.now()
                _smoothVx = 0
                _smoothVy = 0
                root.requestPhysics()
            }
        }

        onPositionChanged: (mouse) => {
            if (root.isRotating && (mouse.buttons & Qt.RightButton)) {
                var cx = root.width / 2
                var cy = root.height / 2
                var curAngle = Math.atan2(mouse.y - cy, mouse.x - cx) * 180 / Math.PI
                var delta = curAngle - root._mouseStartAngle
                root.tokenRotation = Math.round(root._rotStartAngle + delta)
            } else if (drag.active) {
                var now = Date.now()
                var dt = (now - _lastDragTime) / 1000.0
                if (dt >= 0.008) {
                    var instVx = (root.x - _lastDragX) / dt
                    var instVy = (root.y - _lastDragY) / dt
                    instVx = Math.max(-2500, Math.min(2500, instVx))
                    instVy = Math.max(-2500, Math.min(2500, instVy))
                    _smoothVx = _smoothVx * 0.35 + instVx * 0.65
                    _smoothVy = _smoothVy * 0.35 + instVy * 0.65
                    _lastDragX = root.x
                    _lastDragY = root.y
                    _lastDragTime = now
                }

                // Cálculo de resortera: ¿está el cursor/token fuera de los límites de la mesa?
                var clamped = root.clampPosition(root.x, root.y)
                var pullDx = root.x - clamped.x
                var pullDy = root.y - clamped.y
                var pullDist = Math.hypot(pullDx, pullDy)

                if (pullDist > 8) {
                    // Modo Resortera: el token se estira elásticamente con resistencia física
                    root.slingshotAnchorX = clamped.x
                    root.slingshotAnchorY = clamped.y
                    root.slingshotPullX = pullDx
                    root.slingshotPullY = pullDy
                    root.slingshotPullDist = pullDist

                    // Resistencia elástica tipo goma de resortera (tensión física no lineal)
                    var maxStretch = 75.0
                    var elasticStretch = Math.min(maxStretch, pullDist * 0.38)
                    var dirX = pullDx / pullDist
                    var dirY = pullDy / pullDist
                    root.x = Math.round(clamped.x + dirX * elasticStretch)
                    root.y = Math.round(clamped.y + dirY * elasticStretch)
                } else {
                    // Dentro de la mesa: confinado normalmente
                    root.slingshotPullDist = 0
                    root.slingshotPullX = 0
                    root.slingshotPullY = 0
                    root.x = clamped.x
                    root.y = clamped.y
                }

                root.requestPhysics()
            }
        }

        onReleased: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                root.isRotating = false
            } else if (mouse.button === Qt.LeftButton) {
                if (root.slingshotPullDist > 14) {
                    // ── Disparo de Resortera (Slingshot) ────────────────────
                    var pullD = root.slingshotPullDist
                    var pX = root.slingshotPullX
                    var pY = root.slingshotPullY
                    var shootDirX = -pX / pullD
                    var shootDirY = -pY / pullD

                    // Velocidad de resortera proporcional al estiramiento
                    var slingshotSpeed = Math.min(2600, Math.max(750, pullD * 15.0 + 450))
                    root.vx = shootDirX * slingshotSpeed
                    root.vy = shootDirY * slingshotSpeed
                    root.vRot = (Math.random() > 0.5 ? 1 : -1) * Math.min(800, slingshotSpeed * 0.35)

                    // Activar modo Súper-Rebote para los próximos 4 impactos
                    root.slingshotBounces = 4
                    root.isEnteringDesk = true
                    root.isPhysicsMoving = true

                    root.slingshotPullDist = 0
                    root.slingshotPullX = 0
                    root.slingshotPullY = 0
                    root.requestPhysics()
                } else {
                    // ── Soltado / Tiro Inercial Normal ───────────────────────
                    root.isEnteringDesk = false
                    root.slingshotPullDist = 0
                    root.slingshotPullX = 0
                    root.slingshotPullY = 0

                    var finalClamped = root.clampPosition(root.x, root.y)
                    root.x = finalClamped.x
                    root.y = finalClamped.y

                    var dtSinceLastMove = (Date.now() - _lastDragTime) / 1000.0
                    if (dtSinceLastMove > 0.08) {
                        _smoothVx = 0
                        _smoothVy = 0
                    }

                    var flingSpeed = Math.hypot(_smoothVx, _smoothVy)
                    if (flingSpeed > 50) {
                        root.vx = _smoothVx * 0.95
                        root.vy = _smoothVy * 0.95
                        var maxSpd = 1600
                        var spd = Math.hypot(root.vx, root.vy)
                        if (spd > maxSpd) {
                            root.vx = (root.vx / spd) * maxSpd
                            root.vy = (root.vy / spd) * maxSpd
                        }
                        root.vRot = Math.max(-400, Math.min(400, (_smoothVx * 0.18 - _smoothVy * 0.12)))
                        root.isPhysicsMoving = true
                        root.requestPhysics()
                    } else {
                        root.vx = 0
                        root.vy = 0
                        root.vRot = 0
                        root.isPhysicsMoving = false
                        root.updateNormalizedPos()
                        root.requestPhysics()
                    }
                }
            }
        }

        onClicked: (mouse) => {
            if (mouse.button === Qt.LeftButton) {
                root.togglePin()
            }
        }
    }

    // ── Banda Elástica Visual de la Resortera ───────────────────────────────
    Item {
        id: slingshotBandVisual
        visible: root.isSlingshotActive
        z: -2

        readonly property real ax: root.slingshotAnchorX - root.x + root.width / 2
        readonly property real ay: root.slingshotAnchorY - root.y + root.height / 2
        readonly property real cx: root.width / 2
        readonly property real cy: root.height / 2
        readonly property real bandLen: Math.hypot(ax - cx, ay - cy)
        readonly property real bandAngle: Math.atan2(ay - cy, ax - cx) * 180 / Math.PI

        // Punto de anclaje luminoso en el borde de la mesa
        Rectangle {
            x: slingshotBandVisual.ax - width / 2
            y: slingshotBandVisual.ay - height / 2
            width: 8
            height: 8
            radius: 4
            color: Theme.accent
            opacity: Math.min(1.0, 0.4 + root.slingshotPullDist / 100.0)
            border.width: 1
            border.color: Qt.lighter(Theme.accent, 1.4)
        }

        // Tira de goma tensada
        Rectangle {
            x: slingshotBandVisual.cx
            y: slingshotBandVisual.cy - height / 2
            width: slingshotBandVisual.bandLen
            height: Math.max(1.8, Math.min(4.0, 4.0 - root.slingshotPullDist * 0.025))
            radius: height / 2
            color: Theme.accent
            opacity: Math.min(0.85, 0.35 + root.slingshotPullDist / 120.0)
            transformOrigin: Item.Left
            rotation: slingshotBandVisual.bandAngle
        }
    }

    // ── Tooltip Flotante de Especificaciones ────────────────────────────────
    // Presentación vertical nítida (billboard), con clamp horizontal y auto-flip vertical
    Item {
        id: tooltipContainer

        property bool isExpanded: (root.isHovered || root.pinned) && !root.isDragging && !root.isRotating && !root.isPhysicsMoving
        visible: opacity > 0.001
        z: root.pinned ? 10000 : 500

        width: Math.max(200, specCol.implicitWidth + 20)
        height: specCol.implicitHeight + 18

        // Clamping horizontal estricto dentro del ancho visible del escritorio
        x: {
            var ideal = (root.width - width) / 2
            if (!root.parent) return ideal
            var absX = root.x + ideal
            var minX = 10
            var maxX = root.parent.width - width - 10
            if (absX < minX) return minX - root.x
            if (absX > maxX) return maxX - root.x
            return ideal
        }

        // Auto-flip vertical y clamp absoluto para no salirse jamás del contenedor
        readonly property bool showBelow: {
            var spaceBelow = (root.parent ? root.parent.height : 600) - (root.y + root.height)
            var spaceAbove = root.y - (root.deskTopY > 0 ? root.deskTopY : 20)
            if (spaceBelow >= height + 14) return true
            if (spaceAbove >= height + 14) return false
            return spaceBelow >= spaceAbove
        }

        y: {
            var idealY = showBelow ? (root.height + 8) : (-height - 8)
            var absY = root.y + idealY
            if (absY < 6) return 6 - root.y
            if (root.parent && absY + height > root.parent.height - 6) {
                return (root.parent.height - 6 - height) - root.y
            }
            return idealY
        }

        // Cálculo del punto de pivote más cercano al cursor al momento de abrirse
        property int calculatedPivot: Item.Top

        function computePivot() {
            var cx = dragArea.containsMouse ? dragArea.mouseX : (root.width / 2)
            var cy = dragArea.containsMouse ? dragArea.mouseY : (root.height / 2)
            var relX = cx - tooltipContainer.x
            var relY = cy - tooltipContainer.y
            var w = tooltipContainer.width
            var h = tooltipContainer.height

            if (relY <= h * 0.25) {
                if (relX < w * 0.35) return Item.TopLeft
                if (relX > w * 0.65) return Item.TopRight
                return Item.Top
            } else if (relY >= h * 0.75) {
                if (relX < w * 0.35) return Item.BottomLeft
                if (relX > w * 0.65) return Item.BottomRight
                return Item.Bottom
            } else {
                if (relX < w * 0.35) return Item.Left
                if (relX > w * 0.65) return Item.Right
                return Item.Center
            }
        }

        Connections {
            target: root
            function onIsHoveredChanged() {
                if (root.isHovered && !root.pinned) {
                    tooltipContainer.calculatedPivot = tooltipContainer.computePivot()
                }
            }
            function onPinnedChanged() {
                if (root.pinned) {
                    tooltipContainer.calculatedPivot = tooltipContainer.computePivot()
                }
            }
        }

        transformOrigin: calculatedPivot

        opacity: isExpanded ? 1.0 : 0.0
        scale: isExpanded ? 1.0 : 0.001

        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation {
                spring:  10.00
                damping: 0.65
                mass:    1.00
                epsilon: 0.005
            }
        }

        Behavior on opacity {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation {
                duration: tooltipContainer.isExpanded ? 160 : 120
                easing.type: Easing.OutCubic
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: 10
            color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.08), 1.0)
            border.color: root.pinned
                ? Theme.accent
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.20)
            border.width: root.pinned ? 1.5 : 1

            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: Qt.rgba(0, 0, 0, 0.5)
                shadowBlur: 0.6
                shadowVerticalOffset: 4
            }

            // Deshabilita hitboxes y absorbe todos los eventos de mouse de objetos por debajo
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                preventStealing: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                onPressed: (mouse) => mouse.accepted = true
                onReleased: (mouse) => mouse.accepted = true
                onClicked: (mouse) => mouse.accepted = true
                onDoubleClicked: (mouse) => mouse.accepted = true
            }

            ColumnLayout {
                id: specCol
                anchors.fill: parent
                anchors.margins: 10
                spacing: 5

                // Cabecera del Tooltip (sin el texto de fijado)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    TextEdit {
                        id: headerTitleText
                        Layout.fillWidth: true
                        text: root.tokenTitle
                        color: Theme.accent
                        readOnly: true
                        selectByMouse: root.pinned
                        activeFocusOnPress: root.pinned
                        wrapMode: TextEdit.NoWrap
                        selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                        selectedTextColor: Theme.accent
                        font {
                            pixelSize: 11
                            bold: true
                            family: Theme.fontFamilyDisplay
                        }

                        cursorDelegate: Component {
                            Rectangle {
                                width: 2; radius: 1
                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.RightButton
                            enabled: root.pinned
                            cursorShape: root.pinned ? Qt.IBeamCursor : Qt.ArrowCursor
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton && root.contextMenu) {
                                    root.contextMenu.open(parent)
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                }

                // Filas de Especificaciones
                Repeater {
                    model: root.tokenRows

                    delegate: RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.preferredWidth: 105
                            text: modelData.label || ""
                            color: Theme.muted
                            elide: Text.ElideRight
                            font {
                                pixelSize: 10
                                family: Theme.fontFamily
                            }
                        }

                        TextEdit {
                            id: valEdit
                            Layout.fillWidth: true
                            text: modelData.value || "—"
                            color: Theme.text
                            readOnly: true
                            selectByMouse: root.pinned
                            activeFocusOnPress: root.pinned
                            wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
                            selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                            selectedTextColor: Theme.text

                            font {
                                pixelSize: 10
                                family: Theme.fontFamilyMonospace
                            }

                            cursorDelegate: Component {
                                Rectangle {
                                    width: 2; radius: 1
                                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.RightButton
                                enabled: root.pinned
                                cursorShape: root.pinned ? Qt.IBeamCursor : Qt.ArrowCursor
                                onClicked: (mouse) => {
                                    if (mouse.button === Qt.RightButton && root.contextMenu) {
                                        root.contextMenu.open(parent)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
