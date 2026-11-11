import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0
import ".."

Item {
    id: root

    required property var stateRef
    property real screenWidth: parent ? parent.width : 1920
    property real screenHeight: parent ? parent.height : 1080
    property string screenName: ""
    property bool isPrimaryScreen: false
    property var screen: null

    anchors.fill: parent

    property bool isSelecting: false
    property real startX: 0
    property real startY: 0
    property real currentX: 0
    property real currentY: 0
    property var candidateIds: []

    readonly property real boxX: Math.min(startX, currentX)
    readonly property real boxY: Math.min(startY, currentY)
    readonly property real boxW: Math.abs(currentX - startX)
    readonly property real boxH: Math.abs(currentY - startY)
    readonly property real dragDistance: Math.hypot(currentX - startX, currentY - startY)

    function startDrag(mx, my) {
        startX = mx
        startY = my
        currentX = mx
        currentY = my
        isSelecting = true
        candidateIds = []
    }

    function updateDrag(mx, my) {
        if (!isSelecting) return
        currentX = mx
        currentY = my
        if (dragDistance > 6) {
            candidateIds = calculateIntersections()
        }
    }

    function endDrag(modifiers) {
        if (!isSelecting) return
        var isShift = !!(modifiers & Qt.ShiftModifier)
        if (dragDistance > 6) {
            var hits = calculateIntersections()
            root.stateRef.selectMultipleObjects(hits, isShift)
        } else {
            root.stateRef.selectObject("", false)
        }
        isSelecting = false
        candidateIds = []
    }

    function isObjectVisibleHere(obj) {
        if (!obj || obj.type === "wallpaper_mask") return false
        var ts = obj.targetScreen ?? "all"
        if (ts === "all") return true
        if (ts === "primary") return root.isPrimaryScreen
        if (ts === "secondary") {
            var screens = Quickshell.screens ?? []
            if (screens.length > 1) {
                return (root.screen === screens[1]) || (root.screenName !== "" && screens[1] && root.screenName === screens[1].name)
            }
            return root.isPrimaryScreen
        }
        if (root.screenName !== "" && ts === root.screenName) return true
        var allScreens = Quickshell.screens ?? []
        var exists = false
        for (var i = 0; i < allScreens.length; i++) {
            if (allScreens[i] && allScreens[i].name === ts) {
                exists = true
                break
            }
        }
        if (!exists) return root.isPrimaryScreen
        return false
    }

    function calculateIntersections() {
        if (!root.stateRef || !root.stateRef.objects) return []
        var bL = root.boxX
        var bR = root.boxX + root.boxW
        var bT = root.boxY
        var bB = root.boxY + root.boxH

        var matched = []
        var objs = root.stateRef.objects

        for (var i = 0; i < objs.length; i++) {
            var o = objs[i]
            if (o.locked) continue
            if (o.type === "wallpaper_mask") continue
            // Si es hijo de grupo, seleccionamos a nivel de grupo contenedor
            if (o.groupId) continue
            if (!isObjectVisibleHere(o)) continue

            var ox = Math.round((o.posX_ratio ?? 0.5) * root.screenWidth)
            var oy = Math.round((o.posY_ratio ?? 0.5) * root.screenHeight)
            var ow = o.type === "group"
                ? (o.groupWidth || 200)
                : Math.max(30, (o.activeContentWidth > 0 ? o.activeContentWidth : (o.baseWidth || 320)) * (o.scaleX || 1.0) * (o.uniformScale || 1.0))
            var oh = o.type === "group"
                ? (o.groupHeight || 200)
                : Math.max(30, (o.activeContentHeight > 0 ? o.activeContentHeight : (o.baseHeight || 130)) * (o.scaleY || 1.0) * (o.uniformScale || 1.0))

            var oLeft = ox - ow / 2
            var oRight = ox + ow / 2
            var oTop = oy - oh / 2
            var oBottom = oy + oh / 2

            // Colisión AABB
            if (bL <= oRight && bR >= oLeft && bT <= oBottom && bB >= oTop) {
                matched.push(o.id)
            }
        }
        return matched
    }

    readonly property real zoomLevel: (root.stateRef && root.stateRef.canvasZoom > 0.001) ? root.stateRef.canvasZoom : 1.0
    readonly property real marqueeScale: Math.max(0.15, Math.min(1.25, 1.0 / zoomLevel))

    // Rectángulo visual del marco elástico (Estilo Figma)
    Rectangle {
        visible: root.isSelecting && root.dragDistance > 6
        x: root.boxX
        y: root.boxY
        width: root.boxW
        height: root.boxH
        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15)
        border.color: Theme.accent
        border.width: Math.max(0.2, 1.5 * root.marqueeScale)
        radius: Math.max(1, Math.round(2 * root.marqueeScale))
    }

    // Badge con contador de capas seleccionadas
    Rectangle {
        visible: root.isSelecting && root.dragDistance > 6 && root.candidateIds.length > 0
        x: Math.min(root.screenWidth - width - 12, Math.max(12, root.currentX + 14))
        y: Math.min(root.screenHeight - height - 12, Math.max(12, root.currentY + 14))
        height: 22
        implicitWidth: badgeTxt.implicitWidth + 16
        radius: 6
        scale: root.marqueeScale
        transformOrigin: Item.TopLeft
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.90)
        border.color: Theme.accent
        border.width: 1

        RowLayout {
            anchors.centerIn: parent
            spacing: 4
            Text {
                id: badgeTxt
                text: root.candidateIds.length + (root.candidateIds.length === 1 ? " capa" : " capas")
                color: Theme.accent
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
            }
        }
    }
}
