import QtQuick
import Quickshell
import CripertoShell 1.0

Item {
    id: root

    // API Pública
    property bool active: true
    property real shapeMode: 0.0          // 0 = sdf rectangular analítico, 1 = máscara alpha
    property var maskSource: null         // Item o ShaderEffectSource para shapeMode 1
    property bool maskSourceIsTexture: false // true si maskSource ya es un ShaderEffectSource mipmapeado
    property var sharedSource: null       // ShaderEffectSource global del wallpaper
    property Item wallpaperItem: null     // Item de wallpaper si sharedSource es null

    property real radiusTopLeft: 16
    property real radiusTopRight: 16
    property real radiusBottomRight: 16
    property real radiusBottomLeft: 16

    property real bezel: 18
    property real thickness: 24
    property real ior: 1.5
    property real dispersion: 0.06
    property real frost: 1.5
    property real saturation: 1.25
    property real rim: 0.75
    property real lightAngle: 315
    property color tintColor: "#000000"
    property var tintGradient: null
    property real tintAmount: 0.12

    readonly property bool hasTintGradient: Boolean(root.tintGradient && root.tintGradient.enabled)

    property point centerPos: Qt.point(x + width * 0.5, y + height * 0.5)
    property size screenSize: Qt.size(1920, 1080)
    property real rotation: 0.0
    property vector4d shapeParams: Qt.vector4d(0, 0, 0, 0)

    // Gamemode y visibilidad
    readonly property bool isGamemodeActive: (typeof GamemodeService !== "undefined" && !!GamemodeService.gamemodeActive) || (typeof LockEnv !== "undefined" && !!LockEnv.gamemodeActive)
    readonly property bool effectiveActive: root.visible && root.active && !isGamemodeActive

    // Fallback de Textura si no se provee sharedSource
    ShaderEffectSource {
        id: fallbackWallSource
        visible: false
        live: root.effectiveActive && root.sharedSource === null
        mipmap: true
        smooth: true
        sourceItem: root.sharedSource === null ? root.wallpaperItem : null
        sourceRect: root.wallpaperItem ? Qt.rect(-root.wallpaperItem.x, -root.wallpaperItem.y, root.screenSize.width, root.screenSize.height) : Qt.rect(0, 0, root.screenSize.width, root.screenSize.height)
        width: root.screenSize.width
        height: root.screenSize.height
        textureSize: root.sharedSource === null ? Qt.size(Math.round(root.screenSize.width), Math.round(root.screenSize.height)) : Qt.size(0, 0)
    }

    readonly property var effectiveSource: root.sharedSource ? root.sharedSource : fallbackWallSource

    // Proxy de Máscara con Mipmap Hardware para Filtrado Trilineal Suave (omitido si ya es textura)
    ShaderEffectSource {
        id: maskSourceProxy
        visible: false
        live: root.effectiveActive && !root.maskSourceIsTexture && (root.shapeMode >= 0.5 && root.shapeMode < 1.5) && root.maskSource !== null
        sourceItem: (!root.maskSourceIsTexture && (root.shapeMode >= 0.5 && root.shapeMode < 1.5)) ? root.maskSource : null
        mipmap: true
        smooth: true
    }

    // En Qt RHI, binding 2 no debe ser null. Si shapeMode no usa máscara, usamos effectiveSource como fallback seguro.
    readonly property var effectiveMask: (root.shapeMode >= 0.5 && root.shapeMode < 1.5 && root.maskSource)
        ? (root.maskSourceIsTexture ? root.maskSource : maskSourceProxy)
        : root.effectiveSource

    // Minitextura 128x128 estática para Tinte con Degradado (carga diferida)
    Loader {
        id: tintGradLoader
        active: root.effectiveActive && root.hasTintGradient
        sourceComponent: Component {
            LockGradientFill {
                width: 128
                height: 128
                visible: false
                active: root.effectiveActive && root.hasTintGradient
                gradientData: root.tintGradient
            }
        }
    }

    ShaderEffectSource {
        id: tintSourceProxy
        visible: false
        live: false
        sourceItem: (root.effectiveActive && root.hasTintGradient && tintGradLoader.item) ? tintGradLoader.item : null
        textureSize: Qt.size(128, 128)
        smooth: true
        onSourceItemChanged: if (sourceItem) root._refreshTintProxy()
        Component.onCompleted: if (sourceItem) root._refreshTintProxy()
    }

    function _refreshTintProxy() {
        if (root.effectiveActive && root.hasTintGradient && tintSourceProxy.sourceItem) {
            Qt.callLater(function() {
                if (!root || !tintSourceProxy || !root.hasTintGradient) return
                tintSourceProxy.scheduleUpdate()
            })
        }
    }

    Connections {
        target: root
        function onTintGradientChanged() { root._refreshTintProxy() }
        function onHasTintGradientChanged() { root._refreshTintProxy() }
        function onEffectiveActiveChanged() { if (root.effectiveActive) root._refreshTintProxy() }
    }

    Connections {
        target: LockEnv
        enabled: root.effectiveActive && root.hasTintGradient
        ignoreUnknownSignals: true
        function onMediaAccentChanged() { root._refreshTintProxy() }
    }

    Connections {
        target: Theme
        enabled: root.hasTintGradient
        ignoreUnknownSignals: true
        function onAccentChanged() { root._refreshTintProxy() }
        function onTextChanged() { root._refreshTintProxy() }
        function onColor1Changed() { root._refreshTintProxy() }
        function onColor2Changed() { root._refreshTintProxy() }
        function onColor3Changed() { root._refreshTintProxy() }
        function onColor4Changed() { root._refreshTintProxy() }
        function onColor5Changed() { root._refreshTintProxy() }
        function onSurfaceChanged() { root._refreshTintProxy() }
        function onBackgroundChanged() { root._refreshTintProxy() }
    }

    readonly property var effectiveTintSrc: (root.hasTintGradient && tintSourceProxy.sourceItem) ? tintSourceProxy : root.effectiveSource

    // Shader de Vidrio Líquido
    ShaderEffect {
        anchors.fill: parent
        visible: root.effectiveActive

        property variant src: root.effectiveSource
        property variant maskSrc: root.effectiveMask
        property variant tintSrc: root.effectiveTintSrc

        property real shapeMode: root.shapeMode
        property real rotationRad: root.rotation * (Math.PI / 180.0)
        property real bezel: Math.max(1.0, root.bezel)
        property vector2d itemSize: Qt.vector2d(Math.max(1.0, root.width), Math.max(1.0, root.height))
        property vector2d screenSize: Qt.vector2d(Math.max(1.0, root.screenSize.width), Math.max(1.0, root.screenSize.height))
        property vector2d centerPos: Qt.vector2d(root.centerPos.x, root.centerPos.y)
        property vector2d lightDir: {
            var rad = root.lightAngle * (Math.PI / 180.0)
            return Qt.vector2d(Math.cos(rad), Math.sin(rad))
        }
        property vector4d cornerRadii: {
            var maxR = Math.min(root.width, root.height) * 0.5
            return Qt.vector4d(
                Math.max(0.0, Math.min(root.radiusTopLeft, maxR)),
                Math.max(0.0, Math.min(root.radiusTopRight, maxR)),
                Math.max(0.0, Math.min(root.radiusBottomRight, maxR)),
                Math.max(0.0, Math.min(root.radiusBottomLeft, maxR))
            )
        }
        property vector4d tintColor: Qt.vector4d(root.tintColor.r, root.tintColor.g, root.tintColor.b, root.tintColor.a)
        property real ior: Math.max(1.0, root.ior)
        property real thickness: root.thickness
        property real dispersion: Math.max(0.0, root.dispersion)
        property real frost: Math.max(0.0, root.frost)
        property real saturation: Math.max(0.0, root.saturation)
        property real tintAmount: Math.max(0.0, Math.min(1.0, root.tintAmount))
        property real rim: Math.max(0.0, root.rim)
        property real useTintGradient: root.hasTintGradient ? 1.0 : 0.0
        property vector4d shapeParams: root.shapeParams

        fragmentShader: Qt.resolvedUrl("../shaders/liquid_glass.frag.qsb")
    }
}
