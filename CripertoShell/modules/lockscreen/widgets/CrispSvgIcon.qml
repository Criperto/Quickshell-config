// CrispSvgIcon.qml — Renderizado SVG súper-muestreado (256x256+ con mipmapping)
// Evita pixelación al aplicar colorización/gradiente vía MultiEffect o zoom del canvas.
import QtQuick
import QtQuick.Effects
import QtQuick.Window
import CripertoShell 1.0

Item {
    id: root

    property string source: ""
    property color colorizationColor: Theme.text
    property var gradientData: null
    property bool colorizeEnabled: true
    property real brightness: 0.0
    property int minBufferSize: 128
    property bool glassMaskOnly: false
    property real iconScale: 1.0
    property int iconScaleDuration: 150
    property bool animateScale: false

    readonly property bool hasGradient: Boolean(gradientData && gradientData.enabled)
    readonly property alias maskItem: iconBuffer
    readonly property alias imageItem: iconImage

    Item {
        id: iconBuffer
        readonly property real targetW: Math.max(1, root.width)
        readonly property real targetH: Math.max(1, root.height)
        readonly property int baseSize: {
            var req = Math.max(root.minBufferSize, Math.ceil(Math.max(targetW, targetH)))
            if (req <= 64) return 64
            if (req <= 128) return 128
            if (req <= 256) return 256
            return 512
        }
        width: baseSize
        height: baseSize
        anchors.centerIn: parent
        scale: Math.min(targetW, targetH) / baseSize
        transformOrigin: Item.Center
        visible: !root.glassMaskOnly

        Image {
            id: iconImage
            anchors.fill: parent
            source: root.source
            sourceSize: Qt.size(iconBuffer.baseSize, iconBuffer.baseSize)
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true

            scale: root.iconScale
            Behavior on scale {
                enabled: root.animateScale && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: root.iconScaleDuration; easing.type: Easing.OutCubic }
            }

            layer.enabled: root.visible && root.colorizeEnabled && !root.glassMaskOnly && root.source !== "" && (Window.window ? Window.window.visible : true)
            layer.smooth: true
            layer.mipmap: true
            layer.effect: root.hasGradient ? svgGradEffectComp : svgSolidEffectComp

            Component {
                id: svgSolidEffectComp
                MultiEffect {
                    colorization: 1.0
                    colorizationColor: root.colorizationColor
                    brightness: root.brightness
                }
            }
            Component {
                id: svgGradEffectComp
                LockGradientEffect {
                    gradientData: root.gradientData
                }
            }
        }
    }
}
