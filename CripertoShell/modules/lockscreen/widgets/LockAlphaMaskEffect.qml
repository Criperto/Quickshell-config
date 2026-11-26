import QtQuick

ShaderEffect {
    id: root

    property variant source
    property variant maskSource
    property real inverted: 0.0

    fragmentShader: Qt.resolvedUrl("../../../Services/shaders/alpha_mask.frag.qsb")
}
