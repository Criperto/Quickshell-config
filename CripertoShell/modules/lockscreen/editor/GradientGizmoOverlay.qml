import QtQuick
import CripertoShell 1.0
import ".."

Item {
    id: root

    required property var stateRef
    property real gizmoScale: 1.0

    readonly property bool isStrokeTarget: Boolean(root.stateRef && root.stateRef.activeGradientTarget === "stroke")
    readonly property var rawGrad: root.stateRef
        ? (root.isStrokeTarget ? root.stateRef.strokeGradient : root.stateRef.gradient)
        : null
    readonly property var grad: LockGradientUtils.sanitize(root.rawGrad)
    readonly property string gradType: grad.type
    readonly property bool showP2: gradType === "radial" || gradType === "angular" || gradType === "diamond"

    readonly property real p0px: grad.p0x * width
    readonly property real p0py: grad.p0y * height
    readonly property real p1px: grad.p1x * width
    readonly property real p1py: grad.p1y * height
    readonly property real p2px: grad.p2x * width
    readonly property real p2py: grad.p2y * height

    visible: Boolean(root.stateRef && root.stateRef.gradientHandlesVisible)
    enabled: visible
    z: 45

    function commitGrad(nextG, immediate) {
        if (!root.stateRef) return
        var clean = LockGradientUtils.clone(nextG)
        if (root.isStrokeTarget) {
            root.stateRef.strokeGradient = clean
        } else {
            root.stateRef.gradient = clean
        }
        if (immediate) {
            root.stateRef.syncToSelectedObject(true)
            root.stateRef.pushHistorySnapshotDebounced("Ajustar Degradado en Lienzo")
        }
    }

    onRawGradChanged: guideCanvas.requestPaint()
    onWidthChanged: guideCanvas.requestPaint()
    onHeightChanged: guideCanvas.requestPaint()
    onVisibleChanged: if (visible) guideCanvas.requestPaint()

    // Canvas con Líneas Guía, Elipse Radial, Anillo Angular o Rombo Diamante
    Canvas {
        id: guideCanvas
        anchors.fill: parent
        z: 1

        onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            if (!root.visible || width < 2 || height < 2) return

            var x0 = root.p0px, y0 = root.p0py
            var x1 = root.p1px, y1 = root.p1py
            var x2 = root.p2px, y2 = root.p2py

            ctx.save()

            // En Radial / Angular / Diamante: dibujar contorno guía afín transformado por [P1-P0, P2-P0]
            if (root.gradType === "radial" || root.gradType === "angular") {
                ctx.beginPath()
                ctx.setLineDash([5, 4])
                ctx.strokeStyle = "rgba(255, 255, 255, 0.55)"
                ctx.lineWidth = Math.max(1.0, 1.5 * root.gizmoScale)
                for (var s = 0; s <= 48; s++) {
                    var a = (s / 48.0) * Math.PI * 2.0
                    var px = x0 + (x1 - x0) * Math.cos(a) + (x2 - x0) * Math.sin(a)
                    var py = y0 + (y1 - y0) * Math.cos(a) + (y2 - y0) * Math.sin(a)
                    if (s === 0) ctx.moveTo(px, py)
                    else ctx.lineTo(px, py)
                }
                ctx.stroke()
            } else if (root.gradType === "diamond") {
                var dx1 = x1 - x0, dy1 = y1 - y0
                var dx2 = x2 - x0, dy2 = y2 - y0
                ctx.beginPath()
                ctx.setLineDash([5, 4])
                ctx.strokeStyle = "rgba(255, 255, 255, 0.55)"
                ctx.lineWidth = Math.max(1.0, 1.5 * root.gizmoScale)
                ctx.moveTo(x0 + dx1, y0 + dy1)
                ctx.lineTo(x0 + dx2, y0 + dy2)
                ctx.lineTo(x0 - dx1, y0 - dy1)
                ctx.lineTo(x0 - dx2, y0 - dy2)
                ctx.closePath()
                ctx.stroke()
            }

            // Eje secundario P0 -> P2
            if (root.showP2) {
                ctx.beginPath()
                ctx.setLineDash([4, 3])
                ctx.strokeStyle = "rgba(0, 0, 0, 0.55)"
                ctx.lineWidth = Math.max(2.5, 3.0 * root.gizmoScale)
                ctx.moveTo(x0, y0)
                ctx.lineTo(x2, y2)
                ctx.stroke()

                ctx.beginPath()
                ctx.setLineDash([4, 3])
                ctx.strokeStyle = "rgba(255, 255, 255, 0.85)"
                ctx.lineWidth = Math.max(1.0, 1.5 * root.gizmoScale)
                ctx.moveTo(x0, y0)
                ctx.lineTo(x2, y2)
                ctx.stroke()
            }

            // Eje principal P0 -> P1 (halo oscuro + trazo blanco nítido)
            ctx.setLineDash([])
            ctx.beginPath()
            ctx.strokeStyle = "rgba(0, 0, 0, 0.65)"
            ctx.lineWidth = Math.max(3.0, 4.0 * root.gizmoScale)
            ctx.moveTo(x0, y0)
            ctx.lineTo(x1, y1)
            ctx.stroke()

            ctx.beginPath()
            ctx.strokeStyle = "#ffffff"
            ctx.lineWidth = Math.max(1.5, 2.0 * root.gizmoScale)
            ctx.moveTo(x0, y0)
            ctx.lineTo(x1, y1)
            ctx.stroke()

            ctx.restore()
        }
    }

    // Stops Intermedios Arrastrables sobre el Eje P0 -> P1
    Repeater {
        model: root.grad.stops

        delegate: Item {
            id: axisStopNode
            required property var modelData
            required property int index

            readonly property bool isEndpoint: (index === 0 || index === root.grad.stops.length - 1)
            readonly property bool isSelected: root.stateRef && root.stateRef.selectedGradientStopIndex === index
            readonly property color nodeColor: LockGradientUtils.resolveStopColor(modelData)

            visible: root.visible && !isEndpoint
            x: root.p0px + (root.p1px - root.p0px) * modelData.pos
            y: root.p0py + (root.p1py - root.p0py) * modelData.pos
            z: isSelected ? 6 : 3

            Rectangle {
                anchors.centerIn: parent
                width: 12
                height: 12
                radius: 6
                scale: (stopAxisMa.pressed ? 1.3 : (stopAxisMa.containsMouse ? 1.15 : 1.0)) * root.gizmoScale
                color: axisStopNode.nodeColor
                border.color: axisStopNode.isSelected ? Theme.accent : "#ffffff"
                border.width: axisStopNode.isSelected ? 2.5 : 1.5

                MouseArea {
                    id: stopAxisMa
                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    preventStealing: true

                    onPressed: {
                        if (root.stateRef) {
                            root.stateRef.selectedGradientStopIndex = axisStopNode.index
                            root.stateRef.beginTransaction(I18n.t("lockscreen.editor.actions.move_gradient_stop", "Move Gradient Stop"))
                            root.stateRef.isInteracting = true
                            root.stateRef.activeInteractionType = "gradient"
                        }
                    }
                    onPositionChanged: mouse => {
                        if (!pressed) return
                        var lp = root.mapFromItem(stopAxisMa, mouse.x, mouse.y)
                        var vx = root.p1px - root.p0px
                        var vy = root.p1py - root.p0py
                        var len2 = vx * vx + vy * vy
                        if (len2 < 1e-4) return
                        var t = ((lp.x - root.p0px) * vx + (lp.y - root.p0py) * vy) / len2
                        t = Math.max(0.01, Math.min(0.99, Math.round(t * 100) / 100))

                        var nextG = LockGradientUtils.clone(root.grad)
                        if (axisStopNode.index >= 0 && axisStopNode.index < nextG.stops.length) {
                            var ref = nextG.stops[axisStopNode.index]
                            ref.pos = t
                            nextG.stops.sort(function(a, b) { return a.pos - b.pos })
                            var ni = nextG.stops.indexOf(ref)
                            if (ni !== -1 && root.stateRef) root.stateRef.selectedGradientStopIndex = ni
                            root.commitGrad(nextG, false)
                        }
                    }
                    onReleased: {
                        root.commitGrad(root.grad, true)
                        if (root.stateRef) {
                            root.stateRef.isInteracting = false
                            root.stateRef.activeInteractionType = ""
                            root.stateRef.endTransaction()
                        }
                    }
                    onCanceled: {
                        if (root.stateRef) {
                            root.stateRef.isInteracting = false
                            root.stateRef.activeInteractionType = ""
                            root.stateRef.cancelTransaction()
                        }
                    }
                }
            }
        }
    }

    // Badge flotante identificando el eje activo (Relleno vs Borde)
    Rectangle {
        id: axisTargetBadge
        readonly property real midX: (root.p0px + root.p1px) * 0.5
        readonly property real midY: (root.p0py + root.p1py) * 0.5
        readonly property real dx: root.p1px - root.p0px
        readonly property real dy: root.p1py - root.p0py
        readonly property real len: Math.max(1.0, Math.hypot(dx, dy))
        readonly property real nx: -dy / len
        readonly property real ny: dx / len
        x: Math.round(midX + nx * 20 - width * 0.5)
        y: Math.round(midY + ny * 20 - height * 0.5)
        width: badgeLbl.implicitWidth + 12
        height: 18
        radius: 9
        z: 8
        enabled: false
        opacity: 0.90
        color: Qt.rgba(0.08, 0.08, 0.12, 0.82)
        border.color: root.isStrokeTarget ? Theme.color4 : Theme.accent
        border.width: 1

        Text {
            id: badgeLbl
            anchors.centerIn: parent
            text: root.isStrokeTarget ? I18n.t("lockscreen.editor.hud.border", "Border") : I18n.t("lockscreen.editor.hud.fill", "Fill")
            color: "#ffffff"
            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
        }
    }

    // Handle P0 (Origen / Stop 0)
    Item {
        id: handleP0
        x: root.p0px
        y: root.p0py
        z: 10

        Rectangle {
            anchors.centerIn: parent
            width: 16
            height: 16
            radius: 8
            scale: (p0Ma.pressed ? 1.3 : (p0Ma.containsMouse ? 1.15 : 1.0)) * root.gizmoScale
            color: (root.grad.stops.length > 0) ? LockGradientUtils.resolveStopColor(root.grad.stops[0]) : Theme.accent
            border.color: "#ffffff"
            border.width: 2.5

            Rectangle {
                anchors.centerIn: parent
                width: 20; height: 20; radius: 10
                color: "transparent"
                border.color: (root.stateRef && root.stateRef.selectedGradientStopIndex === 0) ? Theme.accent : "#000000"
                border.width: 1.5
            }

            MouseArea {
                id: p0Ma
                anchors.fill: parent
                anchors.margins: -8
                hoverEnabled: true
                cursorShape: Qt.SizeAllCursor
                preventStealing: true

                onPressed: {
                    if (root.stateRef) {
                        root.stateRef.selectedGradientStopIndex = 0
                        root.stateRef.beginTransaction(I18n.t("lockscreen.editor.actions.move_gradient_origin", "Move Gradient Origin"))
                        root.stateRef.isInteracting = true
                        root.stateRef.activeInteractionType = "gradient"
                    }
                }
                onPositionChanged: mouse => {
                    if (!pressed) return
                    var lp = root.mapFromItem(p0Ma, mouse.x, mouse.y)
                    var rw = Math.max(1, root.width)
                    var rh = Math.max(1, root.height)
                    var nx = lp.x / rw
                    var ny = lp.y / rh

                    if ((mouse.modifiers & Qt.ShiftModifier) || (root.stateRef && root.stateRef.shiftPressed)) {
                        var snaps = [0.0, 0.25, 0.5, 0.75, 1.0]
                        for (var si = 0; si < snaps.length; si++) {
                            if (Math.abs(nx - snaps[si]) < 0.05) nx = snaps[si]
                            if (Math.abs(ny - snaps[si]) < 0.05) ny = snaps[si]
                        }
                    }

                    var nextG = LockGradientUtils.clone(root.grad)
                    var dx = nx - nextG.p0x
                    var dy = ny - nextG.p0y
                    nextG.p0x = Number(nx.toFixed(4))
                    nextG.p0y = Number(ny.toFixed(4))
                    if (nextG.type !== "linear") {
                        // En radial/angular/diamante, Alt mueve solo P0; sin Alt traslada todo el widget de degradado
                        if (!(mouse.modifiers & Qt.AltModifier)) {
                            nextG.p1x = Number((nextG.p1x + dx).toFixed(4))
                            nextG.p1y = Number((nextG.p1y + dy).toFixed(4))
                            nextG.p2x = Number((nextG.p2x + dx).toFixed(4))
                            nextG.p2y = Number((nextG.p2y + dy).toFixed(4))
                        }
                    } else {
                        var perp = LockGradientUtils.computePerpendicularP2(nextG.p0x, nextG.p0y, nextG.p1x, nextG.p1y, rw, rh)
                        nextG.p2x = Number(perp.x.toFixed(4))
                        nextG.p2y = Number(perp.y.toFixed(4))
                    }
                    root.commitGrad(nextG, false)
                }
                onReleased: {
                    root.commitGrad(root.grad, true)
                    if (root.stateRef) {
                        root.stateRef.isInteracting = false
                        root.stateRef.activeInteractionType = ""
                        root.stateRef.endTransaction()
                    }
                }
                onCanceled: {
                    if (root.stateRef) {
                        root.stateRef.isInteracting = false
                        root.stateRef.activeInteractionType = ""
                        root.stateRef.cancelTransaction()
                    }
                }
            }
        }
    }

    // Handle P1 (Extremo Primario / Radio / Dirección)
    Item {
        id: handleP1
        x: root.p1px
        y: root.p1py
        z: (Math.hypot(root.p1px - root.p0px, root.p1py - root.p0py) < 10) ? 12 : 10

        property real startD1x: 0
        property real startD1y: 0
        property real startD2x: 0
        property real startD2y: 0
        property real startAng1: 0
        property real startLen1: 1

        Rectangle {
            anchors.centerIn: parent
            width: 14
            height: 14
            radius: 3
            scale: (p1Ma.pressed ? 1.3 : (p1Ma.containsMouse ? 1.15 : 1.0)) * root.gizmoScale
            color: (root.grad.stops.length > 0) ? LockGradientUtils.resolveStopColor(root.grad.stops[root.grad.stops.length - 1]) : Theme.accent
            border.color: "#ffffff"
            border.width: 2

            Rectangle {
                anchors.centerIn: parent
                width: 18; height: 18; radius: 4
                color: "transparent"
                border.color: (root.stateRef && root.stateRef.selectedGradientStopIndex === root.grad.stops.length - 1) ? Theme.accent : "#000000"
                border.width: 1.5
            }

            MouseArea {
                id: p1Ma
                anchors.fill: parent
                anchors.margins: -8
                hoverEnabled: true
                cursorShape: Qt.SizeAllCursor
                preventStealing: true

                onPressed: {
                    var rw = Math.max(1, root.width)
                    var rh = Math.max(1, root.height)
                    handleP1.startD1x = (root.grad.p1x - root.grad.p0x) * rw
                    handleP1.startD1y = (root.grad.p1y - root.grad.p0y) * rh
                    handleP1.startD2x = (root.grad.p2x - root.grad.p0x) * rw
                    handleP1.startD2y = (root.grad.p2y - root.grad.p0y) * rh
                    handleP1.startAng1 = Math.atan2(handleP1.startD1y, handleP1.startD1x)
                    handleP1.startLen1 = Math.max(1.0, Math.hypot(handleP1.startD1x, handleP1.startD1y))

                    if (root.stateRef) {
                        root.stateRef.selectedGradientStopIndex = Math.max(0, root.grad.stops.length - 1)
                        root.stateRef.beginTransaction(I18n.t("lockscreen.editor.actions.adjust_gradient_end", "Adjust Gradient End"))
                        root.stateRef.isInteracting = true
                        root.stateRef.activeInteractionType = "gradient"
                    }
                }
                onPositionChanged: mouse => {
                    if (!pressed) return
                    var lp = root.mapFromItem(p1Ma, mouse.x, mouse.y)
                    var rw = Math.max(1, root.width)
                    var rh = Math.max(1, root.height)

                    var vx = lp.x - root.p0px
                    var vy = lp.y - root.p0py
                    var len = Math.max(4.0, Math.hypot(vx, vy))
                    var ang = Math.atan2(vy, vx)

                    if ((mouse.modifiers & Qt.ShiftModifier) || (root.stateRef && root.stateRef.shiftPressed)) {
                        var step = Math.PI / 4.0 // 45 grados
                        ang = Math.round(ang / step) * step
                        vx = Math.cos(ang) * len
                        vy = Math.sin(ang) * len
                    }

                    var nextG = LockGradientUtils.clone(root.grad)
                    nextG.p1x = Number((nextG.p0x + vx / rw).toFixed(4))
                    nextG.p1y = Number((nextG.p0y + vy / rh).toFixed(4))

                    if (nextG.type === "linear") {
                        var perp = LockGradientUtils.computePerpendicularP2(nextG.p0x, nextG.p0y, nextG.p1x, nextG.p1y, rw, rh)
                        nextG.p2x = Number(perp.x.toFixed(4))
                        nextG.p2y = Number(perp.y.toFixed(4))
                    } else {
                        var deltaAng = ang - handleP1.startAng1
                        var scaleLen = len / handleP1.startLen1
                        var cosD = Math.cos(deltaAng)
                        var sinD = Math.sin(deltaAng)
                        var nd2x = (handleP1.startD2x * cosD - handleP1.startD2y * sinD) * scaleLen
                        var nd2y = (handleP1.startD2x * sinD + handleP1.startD2y * cosD) * scaleLen
                        nextG.p2x = Number((nextG.p0x + nd2x / rw).toFixed(4))
                        nextG.p2y = Number((nextG.p0y + nd2y / rh).toFixed(4))
                    }
                    root.commitGrad(nextG, false)
                }
                onReleased: {
                    root.commitGrad(root.grad, true)
                    if (root.stateRef) {
                        root.stateRef.isInteracting = false
                        root.stateRef.activeInteractionType = ""
                        root.stateRef.endTransaction()
                    }
                }
                onCanceled: {
                    if (root.stateRef) {
                        root.stateRef.isInteracting = false
                        root.stateRef.activeInteractionType = ""
                        root.stateRef.cancelTransaction()
                    }
                }
            }
        }
    }

    // Handle P2 (Eje Secundario de Aspecto / Ancho en Radial, Angular, Diamante)
    Item {
        id: handleP2
        visible: root.visible && root.showP2
        x: root.p2px
        y: root.p2py
        z: 9

        Rectangle {
            anchors.centerIn: parent
            width: 12
            height: 12
            radius: 6
            scale: (p2Ma.pressed ? 1.3 : (p2Ma.containsMouse ? 1.15 : 1.0)) * root.gizmoScale
            color: "#ffffff"
            border.color: Theme.accent
            border.width: 2

            MouseArea {
                id: p2Ma
                anchors.fill: parent
                anchors.margins: -8
                hoverEnabled: true
                cursorShape: Qt.SizeAllCursor
                preventStealing: true

                onPressed: {
                    if (root.stateRef) {
                        root.stateRef.beginTransaction(I18n.t("lockscreen.editor.actions.adjust_gradient_width", "Adjust Gradient Width"))
                        root.stateRef.isInteracting = true
                        root.stateRef.activeInteractionType = "gradient"
                    }
                }
                onPositionChanged: mouse => {
                    if (!pressed) return
                    var lp = root.mapFromItem(p2Ma, mouse.x, mouse.y)
                    var rw = Math.max(1, root.width)
                    var rh = Math.max(1, root.height)
                    var vx = lp.x - root.p0px
                    var vy = lp.y - root.p0py
                    if (Math.hypot(vx, vy) < 4.0) return

                    if ((mouse.modifiers & Qt.ShiftModifier) || (root.stateRef && root.stateRef.shiftPressed)) {
                        // Proyectar perpendicular exactamente al eje P0->P1
                        var d1x = root.p1px - root.p0px
                        var d1y = root.p1py - root.p0py
                        var d1Len = Math.max(1.0, Math.hypot(d1x, d1y))
                        var nx = -d1y / d1Len
                        var ny = d1x / d1Len
                        var proj = vx * nx + vy * ny
                        vx = nx * proj
                        vy = ny * proj
                    }

                    var nextG = LockGradientUtils.clone(root.grad)
                    nextG.p2x = Number((nextG.p0x + vx / rw).toFixed(4))
                    nextG.p2y = Number((nextG.p0y + vy / rh).toFixed(4))
                    root.commitGrad(nextG, false)
                }
                onReleased: {
                    root.commitGrad(root.grad, true)
                    if (root.stateRef) {
                        root.stateRef.isInteracting = false
                        root.stateRef.activeInteractionType = ""
                        root.stateRef.endTransaction()
                    }
                }
                onCanceled: {
                    if (root.stateRef) {
                        root.stateRef.isInteracting = false
                        root.stateRef.activeInteractionType = ""
                        root.stateRef.cancelTransaction()
                    }
                }
            }
        }
    }
}
