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

        var d = Math.max(150, focalDistance)
        m.translate(Qt.vector3d(originX, originY, 0))
        m.m43 = -1.0 / d
        if (perspY !== 0.0) m.rotate(perspY, Qt.vector3d(1, 0, 0))
        if (perspX !== 0.0) m.rotate(perspX, Qt.vector3d(0, 1, 0))
        m.translate(Qt.vector3d(-originX, -originY, 0))

        // In 2D Qt Quick scenegraph, the default orthographic camera projection has near/far planes at Z in [-1, 1].
        // 3D rotations cause vertices to move into Z depths of +/- 100px or more, which causes the GPU
        // rasterizer to clip polygons crossing the near/far planes (causing diagonal cuts or half-cut items).
        // By scaling the Z row (m31, m32, m33, m34) by an epsilon (1e-4), depth remains safely inside [-1, 1],
        // completely eliminating clipping artifacts while keeping det(M) != 0 for mouse hit-testing and inversion.
        var eps = 0.0001
        m.m31 = eps * m.m31
        m.m32 = eps * m.m32
        m.m33 = eps * m.m33
        m.m34 = eps * m.m34
        return m
    }
}
