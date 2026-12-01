import QtQuick
import CripertoShell 1.0

Item {
    id: handlesRoot
    anchors.fill: parent

    required property Item gizmoRoot
    required property var stateRef

    readonly property real centerX: width / 2.0
    readonly property real centerY: height / 2.0
    readonly property real radiusX: width / 2.0
    readonly property real radiusY: height / 2.0
    readonly property real radiusHandleInset: Math.max(12 * gizmoRoot.gizmoScale, Math.min(32 * gizmoRoot.gizmoScale, Math.min(width, height) * 0.14))

    function _localMouseDelta(gp, startX, startY) {
        var rotRad = (gizmoRoot.rotation ?? 0.0) * (Math.PI / 180.0)
        return {
            x: (gp.x - startX) * Math.cos(rotRad) + (gp.y - startY) * Math.sin(rotRad),
            y: -(gp.x - startX) * Math.sin(rotRad) + (gp.y - startY) * Math.cos(rotRad)
        }
    }

    function _localPolarFromMouse(ma, mouse) {
        var gp = ma.mapToItem(null, mouse.x, mouse.y)
        var centerGlobal = gizmoRoot.mapToItem(null, centerX, centerY)
        var dx = gp.x - centerGlobal.x
        var dy = gp.y - centerGlobal.y
        var rotRad = (gizmoRoot.rotation ?? 0.0) * (Math.PI / 180.0)
        var localX = dx * Math.cos(rotRad) + dy * Math.sin(rotRad)
        var localY = -dx * Math.sin(rotRad) + dy * Math.cos(rotRad)
        var curDeg = (Math.atan2(localY, localX) * (180.0 / Math.PI) + 90.0) % 360.0
        if (curDeg < 0) curDeg += 360.0
        return { localX: localX, localY: localY, deg: curDeg }
    }

    component ParamDotHandle: Rectangle {
        id: dot
        property color baseColor: Theme.accent
        property string interactionType: ""
        property string transactionTitle: ""
        property real startX: 0
        property real startY: 0
        property real origValue: 0

        signal dragStarted(var gp, var mouse)
        signal dragMoved(var gp, var mouse)

        width: 8
        height: 8
        radius: 4
        color: dotMa.pressed ? Theme.warning : dot.baseColor
        border.color: "#ffffff"
        border.width: 1
        z: 10
        scale: (dotMa.pressed ? 1.5 : (dotHov.hovered ? 1.3 : 1.0)) * handlesRoot.gizmoRoot.gizmoScale
        transformOrigin: Item.Center
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 100; easing.type: Easing.OutBack }
        }
        HoverHandler { id: dotHov }
        MouseArea {
            id: dotMa
            anchors.fill: parent
            anchors.margins: -6
            enabled: dot.visible
            cursorShape: Qt.PointingHandCursor
            preventStealing: true
            onPressed: mouse => {
                var gp = handlesRoot.gizmoRoot.mapToCanvas(dotMa, mouse.x, mouse.y)
                dot.startX = gp.x
                dot.startY = gp.y
                dot.dragStarted(gp, mouse)
                handlesRoot.stateRef.beginTransaction(dot.transactionTitle)
                handlesRoot.stateRef.isInteracting = true
                handlesRoot.stateRef.activeInteractionType = dot.interactionType
            }
            onPositionChanged: mouse => {
                if (pressed) {
                    var gp = handlesRoot.gizmoRoot.mapToCanvas(dotMa, mouse.x, mouse.y)
                    dot.dragMoved(gp, mouse)
                }
            }
            onReleased: {
                handlesRoot.stateRef.isInteracting = false
                handlesRoot.stateRef.activeInteractionType = ""
                handlesRoot.stateRef.commitObjectsNow()
                handlesRoot.stateRef.endTransaction()
            }
            onCanceled: {
                handlesRoot.stateRef.isInteracting = false
                handlesRoot.stateRef.activeInteractionType = ""
                handlesRoot.stateRef.cancelTransaction()
            }
        }
        function getMouseArea() { return dotMa }
    }

    readonly property real geomScaleFactor: (gizmoRoot && gizmoRoot.effBaseW > 0 && gizmoRoot.effBaseH > 0)
        ? Math.max(0.01, Math.min(gizmoRoot.curW / gizmoRoot.effBaseW, gizmoRoot.curH / gizmoRoot.effBaseH))
        : 1.0

    component CornerRadiusDot: ParamDotHandle {
        property string corner: "tl"
        visible: handlesRoot.gizmoRoot.isRectShape && Math.min(handlesRoot.width, handlesRoot.height) >= 54 * handlesRoot.gizmoRoot.gizmoScale
        interactionType: "radius"
        transactionTitle: I18n.t("lockscreen.editor.actions.corner_radius", "Corner radius")
        onDragStarted: {
            var st = handlesRoot.stateRef
            origValue = st.radiusIndependent
                ? (corner === "tl" ? st.radiusTopLeft : (corner === "tr" ? st.radiusTopRight : (corner === "br" ? st.radiusBottomRight : st.radiusBottomLeft)))
                : st.radiusUniform
        }
        onDragMoved: (gp) => {
            var ld = handlesRoot._localMouseDelta(gp, startX, startY)
            var delta = corner === "tl" ? (ld.x + ld.y) : (corner === "tr" ? (-ld.x + ld.y) : (corner === "br" ? (-ld.x - ld.y) : (ld.x - ld.y)))
            var sc = handlesRoot.geomScaleFactor
            var maxR = Math.min(handlesRoot.gizmoRoot.effBaseW, handlesRoot.gizmoRoot.effBaseH) / 2
            var newR = Math.max(0, Math.min(maxR, origValue + (delta * 0.5) / sc))
            if (handlesRoot.stateRef.radiusIndependent) handlesRoot.stateRef.setCornerRadius(corner, newR)
            else handlesRoot.stateRef.setUniformRadius(newR)
        }
    }

    CornerRadiusDot { x: handlesRoot.radiusHandleInset - 4; y: handlesRoot.radiusHandleInset - 4; corner: "tl" }
    CornerRadiusDot { x: handlesRoot.width - handlesRoot.radiusHandleInset - 4; y: handlesRoot.radiusHandleInset - 4; corner: "tr" }
    CornerRadiusDot { x: handlesRoot.width - handlesRoot.radiusHandleInset - 4; y: handlesRoot.height - handlesRoot.radiusHandleInset - 4; corner: "br" }
    CornerRadiusDot { x: handlesRoot.radiusHandleInset - 4; y: handlesRoot.height - handlesRoot.radiusHandleInset - 4; corner: "bl" }

    // Circle handles
    ParamDotHandle {
        id: circleSweepHandle
        visible: handlesRoot.gizmoRoot.isCircleShape
        readonly property real endDeg: ((handlesRoot.stateRef.circleStart ?? 0.0) + (handlesRoot.stateRef.circleSweep ?? 360.0)) % 360.0
        readonly property real aEnd: (endDeg - 90.0) * (Math.PI / 180.0)
        x: Math.round(handlesRoot.centerX + handlesRoot.radiusX * Math.cos(aEnd) - 4)
        y: Math.round(handlesRoot.centerY + handlesRoot.radiusY * Math.sin(aEnd) - 4)
        baseColor: Theme.color1
        interactionType: "circle_sweep"
        transactionTitle: I18n.t("lockscreen.editor.actions.circle_sweep", "Arc sweep")
        onDragMoved: (gp, mouse) => {
            var p = handlesRoot._localPolarFromMouse(getMouseArea(), mouse)
            var start = ((handlesRoot.stateRef.circleStart ?? 0.0) % 360.0 + 360.0) % 360.0
            var sweep = p.deg - start
            while (sweep <= 0) sweep += 360.0
            if (sweep >= 355.0 || sweep <= 5.0) sweep = 360.0
            else if (handlesRoot.stateRef.shiftPressed) {
                sweep = Math.round(sweep / 15.0) * 15.0
                if (sweep < 1) sweep = 15
                if (sweep > 360) sweep = 360
            }
            handlesRoot.stateRef.circleSweep = Number(Math.max(1.0, Math.min(360.0, sweep)).toFixed(1))
        }
    }

    ParamDotHandle {
        id: circleStartHandle
        visible: handlesRoot.gizmoRoot.isCircleShape && ((handlesRoot.stateRef.circleSweep ?? 360.0) < 359.5 || (handlesRoot.stateRef.circleRatio ?? 0.0) > 0.01)
        readonly property real startDeg: ((handlesRoot.stateRef.circleStart ?? 0.0) % 360.0 + 360.0) % 360.0
        readonly property real aStart: (startDeg - 90.0) * (Math.PI / 180.0)
        x: Math.round(handlesRoot.centerX + handlesRoot.radiusX * Math.cos(aStart) - 4)
        y: Math.round(handlesRoot.centerY + handlesRoot.radiusY * Math.sin(aStart) - 4)
        baseColor: Theme.accent
        interactionType: "circle_start"
        transactionTitle: I18n.t("lockscreen.editor.actions.circle_start", "Circle start angle")
        onDragMoved: (gp, mouse) => {
            var deg = handlesRoot._localPolarFromMouse(getMouseArea(), mouse).deg
            if (handlesRoot.stateRef.shiftPressed) deg = (Math.round(deg / 15.0) * 15.0) % 360.0
            handlesRoot.stateRef.circleStart = Number(deg.toFixed(1))
        }
    }

    ParamDotHandle {
        id: circleRatioHandle
        visible: handlesRoot.gizmoRoot.isCircleShape
        readonly property real midDeg: ((handlesRoot.stateRef.circleStart ?? 0.0) + (handlesRoot.stateRef.circleSweep ?? 360.0) / 2.0)
        readonly property real aMid: (midDeg - 90.0) * (Math.PI / 180.0)
        readonly property real cr: handlesRoot.stateRef.circleRatio ?? 0.0
        x: Math.round(handlesRoot.centerX + (handlesRoot.radiusX * cr) * Math.cos(aMid) - 4)
        y: Math.round(handlesRoot.centerY + (handlesRoot.radiusY * cr) * Math.sin(aMid) - 4)
        baseColor: Theme.color2
        interactionType: "circle_ratio"
        transactionTitle: I18n.t("lockscreen.editor.actions.circle_ratio", "Circle inner radius")
        onDragMoved: (gp, mouse) => {
            var p = handlesRoot._localPolarFromMouse(getMouseArea(), mouse)
            var nx = handlesRoot.radiusX > 0 ? (p.localX / handlesRoot.radiusX) : 0
            var ny = handlesRoot.radiusY > 0 ? (p.localY / handlesRoot.radiusY) : 0
            var distRatio = Math.sqrt(nx * nx + ny * ny)
            if (distRatio < 0.04) distRatio = 0.0
            else if (distRatio > 0.95) distRatio = 0.95
            if (handlesRoot.stateRef.shiftPressed) distRatio = Math.round(distRatio * 20.0) / 20.0
            handlesRoot.stateRef.circleRatio = Number(distRatio.toFixed(3))
        }
    }

    // Polygon handles
    ParamDotHandle {
        id: polyRadiusHandle
        visible: handlesRoot.gizmoRoot.isPolygonShape
        readonly property real maxR: Math.min(handlesRoot.radiusX, handlesRoot.radiusY) * 0.45
        readonly property real cr: Math.max(0.0, Math.min(maxR, (handlesRoot.stateRef.polygonRadius ?? 0.0) * handlesRoot.geomScaleFactor))
        readonly property real crOffset: 14.0 + (maxR > 0 ? (cr / maxR) * (handlesRoot.radiusY * 0.5) : 0.0)
        x: Math.round(handlesRoot.centerX - 4)
        y: Math.round((handlesRoot.centerY - handlesRoot.radiusY) + crOffset - 4)
        baseColor: Theme.accent
        interactionType: "poly_radius"
        transactionTitle: I18n.t("lockscreen.editor.actions.poly_radius", "Polygon corner radius")
        onDragStarted: { origValue = handlesRoot.stateRef.polygonRadius ?? 0.0 }
        onDragMoved: (gp) => {
            var ldy = handlesRoot._localMouseDelta(gp, startX, startY).y
            var sc = handlesRoot.geomScaleFactor
            var maxAllowed = Math.min(handlesRoot.gizmoRoot.effBaseW, handlesRoot.gizmoRoot.effBaseH) * 0.45
            handlesRoot.stateRef.polygonRadius = Number(Math.max(0.0, Math.min(maxAllowed, origValue + (ldy * 0.8) / sc)).toFixed(1))
        }
    }

    ParamDotHandle {
        id: polySidesHandle
        visible: handlesRoot.gizmoRoot.isPolygonShape
        readonly property int sides: Math.max(3, handlesRoot.stateRef.polygonSides ?? 3)
        readonly property real a1: -Math.PI / 2.0 + (2.0 * Math.PI / sides)
        x: Math.round(handlesRoot.centerX + handlesRoot.radiusX * Math.cos(a1) - 4)
        y: Math.round(handlesRoot.centerY + handlesRoot.radiusY * Math.sin(a1) - 4)
        baseColor: Theme.color3
        interactionType: "poly_sides"
        transactionTitle: I18n.t("lockscreen.editor.actions.poly_sides", "Polygon side count")
        onDragMoved: (gp, mouse) => {
            var deg = handlesRoot._localPolarFromMouse(getMouseArea(), mouse).deg
            handlesRoot.stateRef.polygonSides = Math.max(3, Math.min(30, Math.round(360.0 / Math.max(12.0, deg))))
        }
    }

    // Star handles
    ParamDotHandle {
        id: starRatioHandle
        visible: handlesRoot.gizmoRoot.isStarShape
        readonly property int pts: Math.max(3, handlesRoot.stateRef.starPoints ?? 5)
        readonly property real aValley: -Math.PI / 2.0 + (Math.PI / pts)
        readonly property real sr: Math.max(0.05, Math.min(0.95, handlesRoot.stateRef.starRatio ?? 0.382))
        x: Math.round(handlesRoot.centerX + (handlesRoot.radiusX * sr) * Math.cos(aValley) - 4)
        y: Math.round(handlesRoot.centerY + (handlesRoot.radiusY * sr) * Math.sin(aValley) - 4)
        baseColor: Theme.color2
        interactionType: "star_ratio"
        transactionTitle: I18n.t("lockscreen.editor.actions.star_ratio", "Star inner ratio")
        onDragMoved: (gp, mouse) => {
            var p = handlesRoot._localPolarFromMouse(getMouseArea(), mouse)
            var nx = handlesRoot.radiusX > 0 ? (p.localX / handlesRoot.radiusX) : 0
            var ny = handlesRoot.radiusY > 0 ? (p.localY / handlesRoot.radiusY) : 0
            var distRatio = Math.max(0.05, Math.min(0.95, Math.sqrt(nx * nx + ny * ny)))
            if (handlesRoot.stateRef.shiftPressed) distRatio = Math.round(distRatio * 20.0) / 20.0
            handlesRoot.stateRef.starRatio = Number(distRatio.toFixed(3))
        }
    }

    ParamDotHandle {
        id: starRadiusHandle
        visible: handlesRoot.gizmoRoot.isStarShape
        readonly property real maxR: Math.min(handlesRoot.radiusX, handlesRoot.radiusY) * 0.45
        readonly property real rad: Math.max(0.0, Math.min(maxR, (handlesRoot.stateRef.starRadius ?? 0.0) * handlesRoot.geomScaleFactor))
        readonly property real crOffset: 14.0 + (maxR > 0 ? (rad / maxR) * (handlesRoot.radiusY * 0.4) : 0.0)
        x: Math.round(handlesRoot.centerX - 4)
        y: Math.round((handlesRoot.centerY - handlesRoot.radiusY) + crOffset - 4)
        baseColor: Theme.accent
        interactionType: "star_radius"
        transactionTitle: I18n.t("lockscreen.editor.actions.star_radius", "Star curvature radius")
        onDragStarted: { origValue = handlesRoot.stateRef.starRadius ?? 0.0 }
        onDragMoved: (gp) => {
            var ldy = handlesRoot._localMouseDelta(gp, startX, startY).y
            var sc = handlesRoot.geomScaleFactor
            var maxAllowed = Math.min(handlesRoot.gizmoRoot.effBaseW, handlesRoot.gizmoRoot.effBaseH) * 0.35
            handlesRoot.stateRef.starRadius = Number(Math.max(0.0, Math.min(maxAllowed, origValue + (ldy * 0.8) / sc)).toFixed(1))
        }
    }

    ParamDotHandle {
        id: starPointsHandle
        visible: handlesRoot.gizmoRoot.isStarShape
        readonly property int pts: Math.max(3, handlesRoot.stateRef.starPoints ?? 5)
        readonly property real a1: -Math.PI / 2.0 + (2.0 * Math.PI / pts)
        x: Math.round(handlesRoot.centerX + handlesRoot.radiusX * Math.cos(a1) - 4)
        y: Math.round(handlesRoot.centerY + handlesRoot.radiusY * Math.sin(a1) - 4)
        baseColor: Theme.color3
        interactionType: "star_points"
        transactionTitle: I18n.t("lockscreen.editor.actions.star_points", "Star point count")
        onDragMoved: (gp, mouse) => {
            var deg = handlesRoot._localPolarFromMouse(getMouseArea(), mouse).deg
            handlesRoot.stateRef.starPoints = Math.max(3, Math.min(30, Math.round(360.0 / Math.max(12.0, deg))))
        }
    }
}
