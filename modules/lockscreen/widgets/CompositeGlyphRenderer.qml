// ─────────────────────────────────────────────────────────────────────────────
// CompositeGlyphRenderer — Renderizador recursivo para subgrupos compuestos
// actuando como glifos únicos dentro del campo de contraseña.
//
// Calcula la caja delimitadora total (bounding box) de todos los hijos (incluyendo
// rotaciones individuales) y los escala uniformemente en el slot del glifo,
// preservando sus posiciones relativas (groupOffsetX, groupOffsetY).
// ─────────────────────────────────────────────────────────────────────────────
import QtQuick
import ".."

Item {
    id: root

    /** Datos del subgrupo contenedor provenientes de EditorState.objects */
    property var groupData: null

    /** Referencia al EditorState para resolver los objetos hijos del grupo */
    property var stateRef: null

    /** Ancho disponible del slot del glifo */
    property real glyphWidth: 16

    /** Alto disponible del slot del glifo */
    property real glyphHeight: 16

    /** Color de reserva para formas sin color asignado */
    property color fallbackColor: "#ffffff"

    implicitWidth: glyphWidth
    implicitHeight: glyphHeight

    readonly property real effRotation: groupData ? (groupData.rotation ?? 0.0) : 0.0
    readonly property real effOpacity: groupData ? (groupData.elementOpacity ?? 1.0) : 1.0

    rotation: effRotation
    opacity: effOpacity

    property var _cachedChildObjects: []
    property string _cachedChildSig: ""

    readonly property var childObjects: {
        if (!groupData || !stateRef || !stateRef.objects) return []
        var gId = groupData.id
        var res = []
        var sigParts = []
        for (var i = 0; i < stateRef.objects.length; i++) {
            var obj = stateRef.objects[i]
            if (obj.groupId === gId) {
                if (obj.isMask === true) continue
                res.push(obj)
                sigParts.push(obj.id + ":" + (obj.groupOffsetX || 0) + ":" + (obj.groupOffsetY || 0) + ":" + (obj.rotation || 0) + ":" + (obj.uniformScale || 1))
            }
        }
        var newSig = sigParts.join(";")
        if (newSig === root._cachedChildSig) {
            return root._cachedChildObjects
        }
        root._cachedChildSig = newSig
        root._cachedChildObjects = res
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
            var cRot = (c.rotation || 0.0) * (Math.PI / 180.0)
            var cosA = Math.abs(Math.cos(cRot))
            var sinA = Math.abs(Math.sin(cRot))
            var bboxW = cw * cosA + ch * sinA
            var bboxH = cw * sinA + ch * cosA
            var left = cx - bboxW / 2
            var right = cx + bboxW / 2
            var top = cy - bboxH / 2
            var bottom = cy + bboxH / 2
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
                readonly property real cRot: (childData.rotation || 0.0) * (Math.PI / 180.0)
                readonly property real cosA: Math.abs(Math.cos(cRot))
                readonly property real sinA: Math.abs(Math.sin(cRot))
                readonly property real rotBBoxW: cw * cosA + ch * sinA
                readonly property real rotBBoxH: cw * sinA + ch * cosA
                readonly property real cx: (childData.groupOffsetX || 0)
                readonly property real cy: (childData.groupOffsetY || 0)

                x: (cx - root.boundsCenterX + root.boundsWidth / 2 - rotBBoxW / 2) * root.fitScale
                y: (cy - root.boundsCenterY + root.boundsHeight / 2 - rotBBoxH / 2) * root.fitScale
                width: rotBBoxW * root.fitScale
                height: rotBBoxH * root.fitScale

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
                        stateRef: root.stateRef
                        glyphWidth: childItem.width
                        glyphHeight: childItem.height
                        fallbackColor: root.fallbackColor
                    }
                }
            }
        }
    }
}
