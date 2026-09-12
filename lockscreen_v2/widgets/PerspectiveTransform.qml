import QtQuick

Matrix4x4 {
    id: pTrans
    property real originX: 0.0
    property real originY: 0.0
    property real perspX: 0.0
    property real perspY: 0.0
    property real focalDistance: 800.0

    matrix: {
        var m = Qt.matrix4x4()
        if (perspX === 0.0 && perspY === 0.0) return m

        var ox = originX
        var oy = originY
        var radX = perspY * (Math.PI / 180.0)
        var radY = perspX * (Math.PI / 180.0)
        var maxZ = ox * Math.abs(Math.sin(radY)) + oy * Math.abs(Math.sin(radX))
        var d = Math.max(Math.max(150, focalDistance), maxZ / 0.85)

        // 1. Rotación alrededor de (0,0,0)
        var rot = Qt.matrix4x4()
        if (perspY !== 0.0) rot.rotate(perspY, Qt.vector3d(1, 0, 0))
        if (perspX !== 0.0) rot.rotate(perspX, Qt.vector3d(0, 1, 0))

        // 2. Traslación para centrar el pivote en (0,0,0)
        var tNeg = Qt.matrix4x4()
        tNeg.translate(Qt.vector3d(-ox, -oy, 0))

        var rotAndT = rot.times(tNeg)

        // 3. Proyección analítica con origen invariante:
        // Tras la división por perspectiva de la GPU (dividiendo por w = 1 - z'/d),
        // x_final = ox + x'/w = (x' + ox * w) / w = (x' - (ox/d)*z' + ox) / w
        // y_final = oy + y'/w = (y' + oy * w) / w = (y' - (oy/d)*z' + oy) / w
        // El centro (ox, oy) queda completamente fijo y la proyección es un espejo perfecto en ±perspX y ±perspY.
        var eps = 0.0001
        var proj = Qt.matrix4x4(
            1, 0, -ox / d,  ox,
            0, 1, -oy / d,  oy,
            0, 0,  eps,     0,
            0, 0, -1.0 / d, 1
        )

        return proj.times(rotAndT)
    }
}
