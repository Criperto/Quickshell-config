import QtQuick
import CripertoShell 1.0

Item {
    id: root

    property var maskItem: null
    property var wallpaperSourceItem: null
    property real featherPx: 0.0
    property real mode: 0.0 // 0 = stencil blanco alpha, 1 = cutout RGB de wallpaperSourceItem
    property bool live: false
    property size maskTextureSize: Qt.size(0, 0)
    readonly property bool _effectiveLive: root.live && root.visible && !GamemodeService.gamemodeActive

    function scheduleUpdate() {
        if (!root || !maskProxy) return
        maskProxy.scheduleUpdate()
        if (root.mode > 0.5 && wpProxy && wpProxy.sourceItem) {
            wpProxy.scheduleUpdate()
        }
    }

    onFeatherPxChanged: if (!root._effectiveLive) scheduleUpdate()
    onModeChanged: if (!root._effectiveLive) Qt.callLater(scheduleUpdate)
    onWallpaperSourceItemChanged: if (!root._effectiveLive) Qt.callLater(scheduleUpdate)
    onMaskItemChanged: if (!root._effectiveLive) Qt.callLater(scheduleUpdate)
    Component.onCompleted: if (!root._effectiveLive) Qt.callLater(scheduleUpdate)

    Connections {
        target: root.maskItem
        enabled: !root._effectiveLive && root.maskItem !== null
        ignoreUnknownSignals: true
        function onStatusChanged() { Qt.callLater(root.scheduleUpdate) }
        function onOpacityChanged() { Qt.callLater(root.scheduleUpdate) }
    }

    ShaderEffectSource {
        id: maskProxy
        visible: false
        sourceItem: root.maskItem
        live: root._effectiveLive
        mipmap: true
        smooth: true
        textureSize: (root.maskTextureSize.width > 0 && root.maskTextureSize.height > 0) ? root.maskTextureSize : Qt.size(0, 0)
    }

    ShaderEffectSource {
        id: wpProxy
        visible: false
        sourceItem: (root.mode > 0.5 && root.wallpaperSourceItem) ? root.wallpaperSourceItem : null
        live: root._effectiveLive && root.mode > 0.5 && root.wallpaperSourceItem !== null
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

        fragmentShader: Qt.resolvedUrl("../shaders/mask_feather.frag.qsb")
    }
}
