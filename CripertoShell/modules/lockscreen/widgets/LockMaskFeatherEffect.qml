import QtQuick

Item {
    id: root

    property var maskItem: null
    property var wallpaperSourceItem: null
    property real featherPx: 0.0
    property real mode: 0.0 // 0 = stencil blanco alpha, 1 = cutout RGB de wallpaperSourceItem
    property bool live: false
    property size maskTextureSize: Qt.size(0, 0)

    function scheduleUpdate() {
        maskProxy.scheduleUpdate()
        if (root.mode > 0.5 && wpProxy.sourceItem) {
            wpProxy.scheduleUpdate()
        }
    }

    onFeatherPxChanged: if (!root.live) scheduleUpdate()
    onMaskItemChanged: if (!root.live) Qt.callLater(scheduleUpdate)
    Component.onCompleted: if (!root.live) Qt.callLater(scheduleUpdate)

    ShaderEffectSource {
        id: maskProxy
        visible: false
        sourceItem: root.maskItem
        live: root.live
        mipmap: true
        smooth: true
        textureSize: (root.maskTextureSize.width > 0 && root.maskTextureSize.height > 0) ? root.maskTextureSize : Qt.size(0, 0)
    }

    ShaderEffectSource {
        id: wpProxy
        visible: false
        sourceItem: (root.mode > 0.5 && root.wallpaperSourceItem) ? root.wallpaperSourceItem : null
        live: root.live && root.mode > 0.5 && root.wallpaperSourceItem !== null
        mipmap: false
        smooth: true
    }

    ShaderEffect {
        anchors.fill: parent
        property variant maskSrc: maskProxy
        property variant wallpaperSrc: (root.mode > 0.5 && root.wallpaperSourceItem) ? wpProxy : maskProxy
        property vector2d itemSize: Qt.vector2d(Math.max(1.0, root.width), Math.max(1.0, root.height))
        property real featherPx: Math.max(0.0, root.featherPx)
        property real mode: root.mode

        fragmentShader: Qt.resolvedUrl("../../../Services/shaders/mask_feather.frag.qsb")
    }
}
