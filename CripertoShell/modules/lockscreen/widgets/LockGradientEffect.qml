import QtQuick
import CripertoShell 1.0
import ".."

ShaderEffect {
    id: root

    property variant source
    property var gradientData: null
    property real useSourceAlpha: 1.0
    property int _themeRev: 0

    // Reactivar evaluación al cambiar tokens de Theme (Pywal/tema)
    Connections {
        target: Theme
        ignoreUnknownSignals: true
        function onAccentChanged() { root._themeRev++ }
        function onTextChanged() { root._themeRev++ }
        function onColor1Changed() { root._themeRev++ }
        function onColor4Changed() { root._themeRev++ }
        function onSurfaceChanged() { root._themeRev++ }
        function onBackgroundChanged() { root._themeRev++ }
    }

    readonly property var _packed: {
        var _r = root._themeRev
        return LockGradientUtils.packUniforms(root.gradientData)
    }

    property real gradType: _packed.gradType
    property real stopCount: _packed.stopCount
    property vector2d itemSize: Qt.vector2d(Math.max(1.0, width), Math.max(1.0, height))
    property vector2d p0: _packed.p0
    property vector2d p1: _packed.p1
    property vector2d p2: _packed.p2
    property vector4d pos03: _packed.pos03
    property vector4d pos47: _packed.pos47
    property vector4d c0: _packed.c0
    property vector4d c1: _packed.c1
    property vector4d c2: _packed.c2
    property vector4d c3: _packed.c3
    property vector4d c4: _packed.c4
    property vector4d c5: _packed.c5
    property vector4d c6: _packed.c6
    property vector4d c7: _packed.c7

    fragmentShader: Qt.resolvedUrl("../../../Services/shaders/gradient_fill.frag.qsb")
}
