import QtQuick
import quickshell 1.0

Item {
    id: root

    required property var stateRef
    property Item underLayer: null
    property var wallpaperItem: null
    property string wallpaperPath: ""
    property real screenWidth: 1920
    property real screenHeight: 1080
    property string screenName: ""
    property bool isPrimaryScreen: false
    property real monitorScaleFactor: 1.0
    property var screen: null
    property bool isParallaxPreviewEnabled: true
    property bool isGlobalParallaxEnabled: true
    property real wallpaperParallaxX: 0
    property real wallpaperParallaxY: 0
    property real wallpaperZoomFactor: 1.0

    anchors.fill: parent

    function isObjectVisibleOnThisScreen(obj) {
        if (!obj) return false
        var ts = obj.targetScreen ?? "all"
        if (ts !== "all") {
            if (ts === "primary" && !root.isPrimaryScreen) return false
            if (ts !== "primary" && ts !== root.screenName) return false
        }
        return true
    }

    // 1. Guías de Cámara y Composición
    CameraGuidelines {
        id: guidelines
        stateRef: root.stateRef
    }

    // 2. Transform Gizmo 2D (Manipulador del Objeto Seleccionado)
    TransformGizmo {
        id: gizmo
        stateRef: root.stateRef
        visible: root.stateRef.hudVisible && (root.isObjectVisibleOnThisScreen(root.stateRef.selectedObject) || gizmo.isDragging)
        screen: root.screen
        screenName: root.screenName
        isPrimaryScreen: root.isPrimaryScreen
        screenWidth: root.screenWidth
        screenHeight: root.screenHeight
        monitorScaleFactor: root.monitorScaleFactor
        wallpaperParallaxX: root.wallpaperParallaxX
        wallpaperParallaxY: root.wallpaperParallaxY
        wallpaperZoomFactor: root.wallpaperZoomFactor
    }

    // 3. Panel Izquierdo: Capas y Elementos
    LayersPanel {
        id: layersPanel
        stateRef: root.stateRef
        underLayer: root.underLayer
        wallpaperItem: root.wallpaperItem
        wallpaperPath: root.wallpaperPath
        screenWidth: root.screenWidth
        screenHeight: root.screenHeight
        screenName: root.screenName

        anchors {
            left: parent.left
            leftMargin: Math.max(12, Math.min(24, Math.round(root.screenWidth * 0.015)))
            verticalCenter: parent.verticalCenter
        }
    }

    // 4. Panel Derecho: Inspector de Propiedades
    InspectorPanel {
        id: inspector
        stateRef: root.stateRef
        underLayer: root.underLayer
        wallpaperItem: root.wallpaperItem
        wallpaperPath: root.wallpaperPath
        screenWidth: root.screenWidth
        screenHeight: root.screenHeight
        screenName: root.screenName
        isGlobalParallaxEnabled: root.isGlobalParallaxEnabled

        anchors {
            right: parent.right
            rightMargin: Math.max(12, Math.min(24, Math.round(root.screenWidth * 0.015)))
            verticalCenter: parent.verticalCenter
        }
    }

    // 5. Barra Inferior de Hints
    BottomHintBar {
        id: hintBar
        stateRef: root.stateRef
        underLayer: root.underLayer
        wallpaperItem: root.wallpaperItem
        wallpaperPath: root.wallpaperPath
        screenWidth: root.screenWidth
        screenHeight: root.screenHeight
        isParallaxPreviewEnabled: root.isParallaxPreviewEnabled
    }
}
