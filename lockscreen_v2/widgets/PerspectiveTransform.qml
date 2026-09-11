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
        return m
    }
}
