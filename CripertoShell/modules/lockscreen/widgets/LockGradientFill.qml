import QtQuick
import CripertoShell 1.0
import ".."

// Relleno de degradado standalone sobre quad (no requiere sourceItem; útil para miniaturas y LiquidGlass tintSrc)
Item {
    id: root

    property var gradientData: null
    property bool active: true

    // Dummy 2x2 como textura GPU real para cumplir binding = 1 sin nullptr en RHI cuando useSourceAlpha == 0.0
    Rectangle {
        id: dummySrc
        width: 2
        height: 2
        color: "#ffffff"
        visible: false
        layer.enabled: root.active
        layer.textureSize: Qt.size(2, 2)
    }

    LockGradientEffect {
        anchors.fill: parent
        source: dummySrc
        useSourceAlpha: 0.0
        gradientData: root.gradientData
    }
}
