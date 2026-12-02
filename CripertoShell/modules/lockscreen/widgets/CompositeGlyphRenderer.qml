// CompositeGlyphRenderer — Renderizador recursivo para subgrupos compuestos
// actuando como glifos únicos dentro del campo de contraseña.
import QtQuick
import ".."

Item {
    id: root

    /** Datos del subgrupo contenedor provenientes de EditorState.objects */
    property var groupData: null

    /** Referencia al EditorState para resolver los objetos hijos del grupo */
    property var stateRef: null

    /** Scope heredado para expresiones dinámicas */
    property string scopeId: "@"

    /** Ancho disponible del slot del glifo */
    property real glyphWidth: 16

    /** Alto disponible del slot del glifo */
    property real glyphHeight: 16

    /** Color de reserva para formas sin color asignado */
    property color fallbackColor: "#ffffff"

    /** Límite de profundidad recursiva para evitar ciclos infinitos */
    property int depth: 0

    implicitWidth: glyphWidth
    implicitHeight: glyphHeight

    readonly property bool isGroupSelected: Boolean(stateRef && groupData && stateRef.selectedObjectId === groupData.id)
    readonly property real effRotation: isGroupSelected ? (stateRef.rotation ?? 0.0) : (groupData ? (groupData.rotation ?? 0.0) : 0.0)
    readonly property real effOpacity: isGroupSelected ? (stateRef.elementOpacity ?? 1.0) : (groupData ? (groupData.elementOpacity ?? 1.0) : 1.0)

    rotation: effRotation
    opacity: effOpacity

    readonly property var rawChildObjects: (groupData && stateRef) ? stateRef.resolvePasswordGlyphs(groupData.id) : []
    readonly property var childObjects: {
        if (!rawChildObjects || rawChildObjects.length === 0) return []
        var out = []
        for (var i = 0; i < rawChildObjects.length; i++) {
            var c = rawChildObjects[i]
            if (!c) continue
            var isSel = stateRef && stateRef.selectedObjectId === c.id
            var vis = isSel ? (stateRef.visible !== false) : (c.visible !== false)
            var isMask = isSel ? !!stateRef.isMask : (c.isMask === true)
            if (vis && !isMask) out.push(c)
        }
        return out
    }

    function _childNum(c, key, defVal) {
        if (stateRef && stateRef.selectedObjectId === c.id && stateRef[key] !== undefined) {
            return stateRef[key]
        }
        return (c[key] !== undefined && c[key] !== null) ? c[key] : defVal
    }

    readonly property var bounds: {
        if (!childObjects || childObjects.length === 0) {
            return { minX: -16, maxX: 16, minY: -16, maxY: 16, width: 32, height: 32, centerX: 0, centerY: 0 }
        }
        var minX = Infinity, maxX = -Infinity, minY = Infinity, maxY = -Infinity
        for (var i = 0; i < childObjects.length; i++) {
            var c = childObjects[i]
            var cx = _childNum(c, "groupOffsetX", 0)
            var cy = _childNum(c, "groupOffsetY", 0)
            var cw = _childNum(c, "baseWidth", 32) * _childNum(c, "scaleX", 1.0) * _childNum(c, "uniformScale", 1.0)
            var ch = _childNum(c, "baseHeight", 32) * _childNum(c, "scaleY", 1.0) * _childNum(c, "uniformScale", 1.0)
            var sType = _childNum(c, "shapeType", "rectangle")
            var isRadial = (sType === "circle" || sType === "star" || sType === "triangle" || sType === "polygon")
            var cRot = _childNum(c, "rotation", 0.0) * (Math.PI / 180.0)
            var cosA = Math.abs(Math.cos(cRot))
            var sinA = Math.abs(Math.sin(cRot))
            var bboxW = isRadial ? Math.hypot(cw * cosA, ch * sinA) : (cw * cosA + ch * sinA)
            var bboxH = isRadial ? Math.hypot(cw * sinA, ch * cosA) : (cw * sinA + ch * cosA)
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

    // Desplazamiento fino de Centrado en el Glifo para grupos compuestos
    readonly property real rawOffsetY: isGroupSelected ? (stateRef.glyphOffsetY ?? 0.0) : (groupData ? (groupData.glyphOffsetY ?? 0.0) : 0.0)
    readonly property real rawOffsetX: isGroupSelected ? (stateRef.glyphOffsetX ?? 0.0) : (groupData ? (groupData.glyphOffsetX ?? 0.0) : 0.0)
    readonly property real effOffsetY: Number((rawOffsetY * (glyphHeight / 16.0)).toFixed(2))
    readonly property real effOffsetX: Number((rawOffsetX * (glyphWidth / 16.0)).toFixed(2))

    Item {
        id: compositeContainer
        width: root.boundsWidth * root.fitScale
        height: root.boundsHeight * root.fitScale
        x: (root.width - width) / 2 + root.effOffsetX
        y: (root.height - height) / 2 + root.effOffsetY

        Repeater {
            model: root.childObjects
            delegate: Item {
                id: childItem
                required property var modelData
                readonly property var childData: modelData
                readonly property real cw: root._childNum(childData, "baseWidth", 32) * root._childNum(childData, "scaleX", 1.0) * root._childNum(childData, "uniformScale", 1.0)
                readonly property real ch: root._childNum(childData, "baseHeight", 32) * root._childNum(childData, "scaleY", 1.0) * root._childNum(childData, "uniformScale", 1.0)
                readonly property string sType: root._childNum(childData, "shapeType", "rectangle")
                readonly property bool isRadial: (sType === "circle" || sType === "star" || sType === "triangle" || sType === "polygon")
                readonly property real cRot: root._childNum(childData, "rotation", 0.0) * (Math.PI / 180.0)
                readonly property real cosA: Math.abs(Math.cos(cRot))
                readonly property real sinA: Math.abs(Math.sin(cRot))
                readonly property real rotBBoxW: isRadial ? Math.hypot(cw * cosA, ch * sinA) : (cw * cosA + ch * sinA)
                readonly property real rotBBoxH: isRadial ? Math.hypot(cw * sinA, ch * cosA) : (cw * sinA + ch * cosA)
                readonly property real cx: root._childNum(childData, "groupOffsetX", 0)
                readonly property real cy: root._childNum(childData, "groupOffsetY", 0)

                x: (cx - root.boundsCenterX + root.boundsWidth / 2 - rotBBoxW / 2) * root.fitScale
                y: (cy - root.boundsCenterY + root.boundsHeight / 2 - rotBBoxH / 2) * root.fitScale
                width: rotBBoxW * root.fitScale
                height: rotBBoxH * root.fitScale

                Loader {
                    id: childLoader
                    anchors.fill: parent
                    source: (childData.type === "group" && root.depth < 8) ? "CompositeGlyphRenderer.qml" : ""
                    sourceComponent: childData.type !== "group" ? microShapeComponent : undefined
                    onLoaded: {
                        if (childData.type === "group" && root.depth < 8 && item) {
                            item.depth = root.depth + 1
                            item.groupData = childData
                            item.stateRef = root.stateRef
                            item.scopeId = Qt.binding(function() { return root.scopeId })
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
                        scopeId: root.scopeId
                        glyphWidth: childItem.width
                        glyphHeight: childItem.height
                        fallbackColor: root.fallbackColor
                    }
                }
            }
        }
    }
}
