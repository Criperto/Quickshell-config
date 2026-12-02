import QtQuick
import CripertoShell 1.0

Item {
    id: root

    required property var stateRef
    required property real screenWidth
    required property real screenHeight
    property real zoomScale: 1.0

    anchors.fill: parent
    z: 48

    readonly property bool isActive: Boolean(
        stateRef
        && !(stateRef.selectedObject && stateRef.selectedObject.groupId)
        && (stateRef.positionMode ?? "ratio") === "anchor"
    )
    visible: isActive

    readonly property real aX: stateRef ? (stateRef.anchorX ?? 0.5) : 0.5
    readonly property real aY: stateRef ? (stateRef.anchorY ?? 0.5) : 0.5
    readonly property real pinX: aX * screenWidth
    readonly property real pinY: aY * screenHeight
    readonly property real objX: stateRef ? stateRef.posX : screenWidth * 0.5
    readonly property real objY: stateRef ? stateRef.posY : screenHeight * 0.5
    readonly property int offX: stateRef ? Math.round(stateRef.anchorOffsetX ?? 0) : 0
    readonly property int offY: stateRef ? Math.round(stateRef.anchorOffsetY ?? 0) : 0

    readonly property string anchorCode: {
        var h = aX < 0.25 ? "L" : (aX > 0.75 ? "R" : "C")
        var v = aY < 0.25 ? "T" : (aY > 0.75 ? "B" : "M")
        return (v === "M" && h === "C") ? "C" : (v + h)
    }

    onPinXChanged: if (visible) tetherCanvas.requestPaint()
    onPinYChanged: if (visible) tetherCanvas.requestPaint()
    onObjXChanged: if (visible) tetherCanvas.requestPaint()
    onObjYChanged: if (visible) tetherCanvas.requestPaint()
    onVisibleChanged: if (visible) tetherCanvas.requestPaint()

    Canvas {
        id: tetherCanvas
        anchors.fill: parent
        antialiasing: true
        onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            if (!root.visible) return

            var dx = root.objX - root.pinX
            var dy = root.objY - root.pinY
            if (Math.hypot(dx, dy) < 4) return

            ctx.save()
            ctx.strokeStyle = Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.72)
            ctx.lineWidth = Math.max(1.0, 1.5 / Math.max(0.25, root.zoomScale))
            ctx.setLineDash([5, 4])
            ctx.beginPath()
            ctx.moveTo(root.pinX, root.pinY)
            ctx.lineTo(root.objX, root.pinY)
            ctx.lineTo(root.objX, root.objY)
            ctx.stroke()
            ctx.restore()
        }
    }

    // Marcador de ancla en el borde/esquina del lienzo
    Rectangle {
        id: pinMarker
        readonly property real invZ: 1.0 / Math.max(0.25, root.zoomScale)
        readonly property real sz: 12 * invZ
        width: sz
        height: sz
        radius: sz * 0.5
        x: Math.max(0, Math.min(root.screenWidth - width, root.pinX - width * 0.5))
        y: Math.max(0, Math.min(root.screenHeight - height, root.pinY - height * 0.5))
        color: Theme.surface
        border.color: Theme.accent
        border.width: Math.max(1.5, 2.0 * invZ)

        Rectangle {
            anchors.centerIn: parent
            width: parent.width * 0.42
            height: width
            radius: width * 0.5
            color: Theme.accent
        }
    }

    // Pill compacta de ΔX / ΔY px
    Rectangle {
        id: deltaPill
        readonly property real invZ: 1.0 / Math.max(0.25, root.zoomScale)
        visible: root.visible && (Math.abs(root.offX) > 0 || Math.abs(root.offY) > 0)
        width: (deltaTxt.implicitWidth + 12) * invZ
        height: (deltaTxt.implicitHeight + 6) * invZ
        radius: 6 * invZ
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.90)
        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
        border.width: Math.max(1, 1 * invZ)

        readonly property real midX: (root.pinX + root.objX) * 0.5
        readonly property real midY: (root.pinY + root.objY) * 0.5
        x: Math.max(6, Math.min(root.screenWidth - width - 6, midX - width * 0.5))
        y: Math.max(6, Math.min(root.screenHeight - height - 6, midY - height * 0.5))

        Text {
            id: deltaTxt
            anchors.centerIn: parent
            scale: deltaPill.invZ
            text: root.anchorCode + "  ΔX " + (root.offX >= 0 ? "+" : "") + root.offX + "  ΔY " + (root.offY >= 0 ? "+" : "") + root.offY + " px"
            color: Theme.accent
            font { family: "monospace"; pixelSize: 9; bold: true }
        }
    }
}
