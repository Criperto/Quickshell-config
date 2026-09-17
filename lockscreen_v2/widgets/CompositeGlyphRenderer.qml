import QtQuick
import ".."

Item {
    id: root

    property var groupData: null
    property var stateRef: null
    property real glyphWidth: 16
    property real glyphHeight: 16
    property color fallbackColor: "#ffffff"

    implicitWidth: glyphWidth
    implicitHeight: glyphHeight

    readonly property real effRotation: groupData ? (groupData.rotation ?? 0.0) : 0.0
    readonly property real effOpacity: groupData ? (groupData.elementOpacity ?? 1.0) : 1.0

    rotation: effRotation
    opacity: effOpacity

    readonly property var childObjects: {
        if (!groupData || !stateRef || !stateRef.objects) return []
        var res = []
        for (var i = 0; i < stateRef.objects.length; i++) {
            if (stateRef.objects[i].groupId === groupData.id) {
                res.push(stateRef.objects[i])
            }
        }
        return res
    }

    readonly property var bounds: {
        if (!childObjects || childObjects.length === 0) {
            return { minX: -16, maxX: 16, minY: -16, maxY: 16, width: 32, height: 32, centerX: 0, centerY: 0 }
        }
        var minX = Infinity, maxX = -Infinity, minY = Infinity, maxY = -Infinity
        for (var i = 0; i < childObjects.length; i++) {
            var c = childObjects[i]
            var cx = c.groupOffsetX || 0
            var cy = c.groupOffsetY || 0
            var cw = (c.baseWidth || 32) * (c.scaleX || 1.0) * (c.uniformScale || 1.0)
            var ch = (c.baseHeight || 32) * (c.scaleY || 1.0) * (c.uniformScale || 1.0)
            var left = cx - cw / 2
            var right = cx + cw / 2
            var top = cy - ch / 2
            var bottom = cy + ch / 2
            if (left < minX) minX = left
            if (right > maxX) maxX = right
            if (top < minY) minY = top
            if (bottom > maxY) maxY = bottom
        }
        var bw = Math.max(1, maxX - minX)
        var bh = Math.max(1, maxY - minY)
        return {
            minX: minX, maxX: maxX, minY: minY, maxY: maxY,
            width: bw, height: bh,
            centerX: (minX + maxX) / 2, centerY: (minY + maxY) / 2
        }
    }

    readonly property real boundsWidth: bounds.width
    readonly property real boundsHeight: bounds.height
    readonly property real boundsCenterX: bounds.centerX
    readonly property real boundsCenterY: bounds.centerY

    readonly property real fitScale: Math.min(
        glyphWidth / Math.max(1, boundsWidth),
        glyphHeight / Math.max(1, boundsHeight)
    )

    // ── Desplazamiento fino de Centrado en el Glifo para grupos compuestos ──
    readonly property real rawOffsetY: groupData ? (groupData.glyphOffsetY ?? 0.0) : 0.0
    readonly property real rawOffsetX: groupData ? (groupData.glyphOffsetX ?? 0.0) : 0.0
    readonly property real effOffsetY: Number((rawOffsetY * (glyphHeight / 16.0)).toFixed(2))
    readonly property real effOffsetX: Number((rawOffsetX * (glyphWidth / 16.0)).toFixed(2))

    Item {
        id: compositeContainer
        width: Math.round(root.boundsWidth * root.fitScale)
        height: Math.round(root.boundsHeight * root.fitScale)
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: root.effOffsetX
        anchors.verticalCenterOffset: root.effOffsetY

        Repeater {
            model: root.childObjects
            delegate: Item {
                id: childItem
                readonly property var childData: modelData
                readonly property real cw: (childData.baseWidth || 32) * (childData.scaleX || 1.0) * (childData.uniformScale || 1.0)
                readonly property real ch: (childData.baseHeight || 32) * (childData.scaleY || 1.0) * (childData.uniformScale || 1.0)
                readonly property real cx: (childData.groupOffsetX || 0)
                readonly property real cy: (childData.groupOffsetY || 0)

                x: (cx - root.boundsCenterX + root.boundsWidth / 2 - cw / 2) * root.fitScale
                y: (cy - root.boundsCenterY + root.boundsHeight / 2 - ch / 2) * root.fitScale
                width: cw * root.fitScale
                height: ch * root.fitScale

                Loader {
                    id: childLoader
                    anchors.fill: parent
                    source: childData.type === "group" ? "CompositeGlyphRenderer.qml" : ""
                    sourceComponent: childData.type !== "group" ? microShapeComponent : undefined
                    onLoaded: {
                        if (childData.type === "group" && item) {
                            item.groupData = childData
                            item.stateRef = root.stateRef
                            item.glyphWidth = Qt.binding(function() { return childItem.width })
                            item.glyphHeight = Qt.binding(function() { return childItem.height })
                            item.fallbackColor = Qt.binding(function() { return root.fallbackColor })
                        }
                    }
                }

                Component {
                    id: microShapeComponent
                    MicroShapeRenderer {
                        shapeData: childData
                        glyphWidth: childItem.width
                        glyphHeight: childItem.height
                        fallbackColor: root.fallbackColor
                    }
                }
            }
        }
    }
}
