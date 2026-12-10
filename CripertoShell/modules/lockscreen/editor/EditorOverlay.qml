import QtQuick
import QtQuick.Effects
import Quickshell
import CripertoShell 1.0
import ".."
import "."

Item {
    id: root

    property var stateRef: null
    property Item underLayer: null
    property var wallpaperItem: null
    property string wallpaperPath: ""
    property real screenWidth: 1920
    property real screenHeight: 1080
    property real hudWidth: screenWidth
    property real hudHeight: screenHeight
    property string screenName: ""
    property bool isPrimaryScreen: false
    property real monitorScaleFactor: 1.0
    property real displayScale: 1.0
    property var screen: null
    property bool isParallaxPreviewEnabled: true
    property bool isGlobalParallaxEnabled: true
    property real wallpaperParallaxX: 0
    property real wallpaperParallaxY: 0
    property real wallpaperZoomFactor: 1.0

    anchors.fill: parent

    readonly property bool isCurrentActiveScreen: root.stateRef ? (root.screen === root.stateRef.activeScreen || (root.screenName !== "" && root.stateRef.activeScreen && root.screenName === root.stateRef.activeScreen.name)) : root.isPrimaryScreen
    readonly property bool showHudPanels: root.isPrimaryScreen

    function isObjectVisibleOnThisScreen(obj) {
        if (!obj || obj.type === "wallpaper_mask") return false
        if (root.isCurrentActiveScreen) return true
        var ts = obj.targetScreen ?? "all"
        var grp = null
        if (obj.groupId && root.stateRef) {
            grp = root.stateRef.getObjectById(obj.groupId)
            if (grp) {
                var isGrpSel = root.stateRef.selectedObjectId === grp.id
                var grpVis = isGrpSel ? (root.stateRef.visible ?? true) : (grp.visible !== false)
                if (!grpVis) return false
                ts = isGrpSel ? (root.stateRef.targetScreen ?? "all") : (grp.targetScreen ?? "all")
            }
        }
        if (ts !== "all") {
            if (ts === "primary" && !root.isPrimaryScreen) return false
            if (ts === "secondary") {
                var screens = Quickshell.screens ?? []
                var isSec = screens.length > 1 && ((root.screen === screens[1]) || (root.screenName !== "" && screens[1] && root.screenName === screens[1].name))
                if (!isSec) return false
            } else if (ts !== "primary") {
                if (root.screenName !== "" && ts !== root.screenName) return false
            }
        }

        // Regla de enfoque / foco
        var isSelfSel = root.stateRef && root.stateRef.selectedObjectId === obj.id
        var selfFm = isSelfSel ? (root.stateRef.focusMode ?? "always") : (obj.focusMode ?? "always")
        var grpFm = (grp && root.stateRef && root.stateRef.selectedObjectId === grp.id)
            ? (root.stateRef.focusMode ?? "always")
            : (grp ? (grp.focusMode ?? "always") : "always")
        var effectiveFm = (grpFm !== "always") ? grpFm : selfFm

        if (effectiveFm !== "always" && root.stateRef && root.stateRef.previewFocusFilter === "realistic") {
            var isCurActive = root.stateRef.activeScreen ? (root.screen === root.stateRef.activeScreen) : root.isPrimaryScreen
            if (effectiveFm === "focused_only" && !isCurActive) return false
            if (effectiveFm === "ambient_only" && isCurActive) return false
        }

        return true
    }

    property alias marquee: marqueeSel

    // Lienzo con Zoom y Pan (Transformación en sintonía con objectsLayer)
    Item {
        id: canvasZoomItem
        width: root.screenWidth
        height: root.screenHeight
        transformOrigin: Item.TopLeft
        scale: root.stateRef ? root.stateRef.canvasZoom : 1.0
        x: root.stateRef ? root.stateRef.canvasPanX : 0
        y: root.stateRef ? root.stateRef.canvasPanY : 0

        // 1. Marco y Etiqueta del Artboard / Mesa de Trabajo (Figma style)
        Rectangle {
            id: artboardBorder
            anchors.fill: parent
            color: "transparent"
            visible: root.stateRef && (Math.abs(root.stateRef.canvasZoom - 1.0) > 0.01 || root.stateRef.canvasPanX !== 0 || root.stateRef.canvasPanY !== 0 || Boolean(root.stateRef.isSimulatedViewport))
            border.color: Qt.rgba(1, 1, 1, 0.45)
            border.width: Math.max(1, Math.round(1.0 / Math.max(0.1, (root.stateRef ? root.stateRef.canvasZoom : 1.0))))
            z: -1
        }

        Item {
            x: 0
            y: -Math.round(22 / Math.max(0.1, (root.stateRef ? root.stateRef.canvasZoom : 1.0)))
            visible: artboardBorder.visible
            z: -1

            Rectangle {
                height: Math.round(18 / Math.max(0.1, (root.stateRef ? root.stateRef.canvasZoom : 1.0)))
                implicitWidth: artboardLabelText.implicitWidth + Math.round(12 / Math.max(0.1, (root.stateRef ? root.stateRef.canvasZoom : 1.0)))
                radius: Math.round(3 / Math.max(0.1, (root.stateRef ? root.stateRef.canvasZoom : 1.0)))
                color: Theme.color0
                border.color: Qt.rgba(1, 1, 1, 0.25)
                border.width: Math.max(1, Math.round(1.0 / Math.max(0.1, (root.stateRef ? root.stateRef.canvasZoom : 1.0))))

                Text {
                    id: artboardLabelText
                    anchors.centerIn: parent
                    text: {
                        var st = root.stateRef
                        var head = (st && st.previewResolutionId && st.previewResolutionId !== "native" && st.activeResolutionPreset)
                            ? st.activeResolutionPreset.label
                            : (root.screenName ? root.screenName : I18n.t("lockscreen.editor.hud.monitor", "Monitor"))
                        var hasScale = Boolean(st && Math.abs((st.previewScale ?? 1.0) - 1.0) > 0.005)
                        var rawInfo = (hasScale && st)
                            ? (" · " + Math.round(st.basePreviewWidth) + " × " + Math.round(st.basePreviewHeight) + " @" + Number(st.previewScale).toFixed(2).replace(/\.00$/, "") + "× → ")
                            : " · "
                        var rotTag = (st && st.previewRotated) ? " ↕" : ""
                        return head + rotTag + rawInfo + Math.round(root.screenWidth) + " × " + Math.round(root.screenHeight)
                            + " (" + Math.round((st ? st.canvasZoom : 1.0) * 100) + "%)"
                    }
                    color: Qt.rgba(1, 1, 1, 0.85)
                    font {
                        family: Theme.fontFamily
                        pixelSize: Math.max(7, Math.round(9 / Math.max(0.1, (root.stateRef ? root.stateRef.canvasZoom : 1.0))))
                        bold: true
                    }
                }
            }
        }

        // 1.1 Marcos de Otras Pantallas en Vista Mundial (World Viewport Figma-Style)
        Repeater {
            model: (Quickshell.screens && Quickshell.screens.length > 1)
                   ? Quickshell.screens
                   : []
            delegate: Item {
                id: otherArtboardItem
                required property var modelData
                readonly property bool isCur: (modelData === root.screen) || (root.screenName !== "" && modelData && root.screenName === modelData.name)
                visible: !isCur
                x: modelData ? (modelData.x - (root.screen ? root.screen.x : 0)) : 0
                y: modelData ? (modelData.y - (root.screen ? root.screen.y : 0)) : 0
                width: (modelData && modelData.width > 0) ? modelData.width : 1920
                height: (modelData && modelData.height > 0) ? modelData.height : 1080

                Rectangle {
                    anchors.fill: parent
                    color: "transparent"
                    border.color: Qt.rgba(1, 1, 1, 0.35)
                    border.width: Math.max(1, Math.round(1.0 / Math.max(0.1, (root.stateRef ? root.stateRef.canvasZoom : 1.0))))
                    z: -1
                }

                Item {
                    x: 0
                    y: -Math.round(22 / Math.max(0.1, (root.stateRef ? root.stateRef.canvasZoom : 1.0)))
                    z: -1
                    Rectangle {
                        height: Math.round(18 / Math.max(0.1, (root.stateRef ? root.stateRef.canvasZoom : 1.0)))
                        implicitWidth: otherArtboardLabel.implicitWidth + Math.round(12 / Math.max(0.1, (root.stateRef ? root.stateRef.canvasZoom : 1.0)))
                        radius: Math.round(3 / Math.max(0.1, (root.stateRef ? root.stateRef.canvasZoom : 1.0)))
                        color: Theme.color0
                        border.color: Qt.rgba(1, 1, 1, 0.25)
                        border.width: Math.max(1, Math.round(1.0 / Math.max(0.1, (root.stateRef ? root.stateRef.canvasZoom : 1.0))))

                        Text {
                            id: otherArtboardLabel
                            anchors.centerIn: parent
                            text: (otherArtboardItem.modelData ? otherArtboardItem.modelData.name : I18n.t("lockscreen.editor.hud.monitor", "Monitor")) + " · " + Math.round(otherArtboardItem.width) + " × " + Math.round(otherArtboardItem.height)
                            color: Qt.rgba(1, 1, 1, 0.75)
                            font {
                                family: Theme.fontFamily
                                pixelSize: Math.max(7, Math.round(9 / Math.max(0.1, (root.stateRef ? root.stateRef.canvasZoom : 1.0))))
                                bold: true
                            }
                        }
                    }
                }
            }
        }

        // 0. Marco de Selección Elástica (Marquee Drag-Select Estilo Figma)
        MarqueeSelection {
            id: marqueeSel
            stateRef: root.stateRef
            screenWidth: root.screenWidth
            screenHeight: root.screenHeight
            screenName: root.screenName
            isPrimaryScreen: root.isPrimaryScreen
            screen: root.screen
        }

        // 1. Guías de Cámara y Composición
        CameraGuidelines {
            id: guidelines
            stateRef: root.stateRef
        }

        // 1.1 Guías Magnéticas Inteligentes (Smart Guides Estilo Figma)
        SmartGuidesOverlay {
            id: smartGuides
            stateRef: root.stateRef
            screenWidth: root.screenWidth
            screenHeight: root.screenHeight
        }

        // 1.2 Visualizador de Relaciones de Máscara de Profundidad (perezoso)
        Loader {
            id: depthMaskVizLoader
            anchors.fill: parent
            z: 50
            active: !!(root.stateRef && root.stateRef.showMaskConnections && root.stateRef.hudVisible && root.stateRef.selectedObject)
            sourceComponent: Component {
                DepthMaskVisualizer {
                    stateRef: root.stateRef
                    screenWidth: root.screenWidth
                    screenHeight: root.screenHeight
                }
            }
        }

        // 1.25 Visualizador de Anclas a Bordes (perezoso)
        Loader {
            id: anchorVizLoader
            anchors.fill: parent
            z: 48
            active: !!(root.stateRef && !root.isInteractivePreview && root.stateRef.hudVisible && root.stateRef.selectedObjectId !== "" && !(root.stateRef.selectedObject && root.stateRef.selectedObject.groupId) && (root.stateRef.positionMode ?? "ratio") === "anchor")
            sourceComponent: Component {
                AnchorVisualizer {
                    stateRef: root.stateRef
                    screenWidth: root.screenWidth
                    screenHeight: root.screenHeight
                    zoomScale: canvasZoomItem.scale
                }
            }
        }

        // 2. Transform Gizmo 2D (Manipulador del Objeto Seleccionado)
        TransformGizmo {
            id: gizmo
            canvasContainer: canvasZoomItem
            stateRef: root.stateRef
            visible: root.stateRef.hudVisible && (root.stateRef.selectedObject ? root.stateRef.selectedObject.type !== "wallpaper_mask" : true) && (root.isObjectVisibleOnThisScreen(root.stateRef.selectedObject) || gizmo.isDragging)
            screen: root.screen
            screenName: root.screenName
            isPrimaryScreen: root.isPrimaryScreen
            screenWidth: root.screenWidth
            screenHeight: root.screenHeight
            monitorScaleFactor: root.monitorScaleFactor
            displayScale: root.displayScale
            wallpaperParallaxX: root.wallpaperParallaxX
            wallpaperParallaxY: root.wallpaperParallaxY
            wallpaperZoomFactor: root.wallpaperZoomFactor
        }
    }

    // 3. Panel Izquierdo: Capas y Elementos (solo pantalla primaria)
    Loader {
        id: layersPanelLoader
        active: root.showHudPanels
        visible: active
        anchors {
            left: parent.left
            leftMargin: Math.max(10, Math.min(18, Math.round(root.hudWidth * 0.012)))
            top: parent.top
            topMargin: Math.max(10, Math.round((root.hudHeight - (hintBarLoader.height + 20) - height) / 2))
        }
        sourceComponent: Component {
            LayersPanel {
                stateRef: root.stateRef
                underLayer: root.underLayer
                wallpaperItem: root.wallpaperItem
                wallpaperPath: root.wallpaperPath
                screenWidth: root.hudWidth
                screenHeight: root.hudHeight
                screenName: root.screenName
            }
        }
    }

    // 4. Panel Derecho: Inspector de Propiedades (solo pantalla primaria)
    Loader {
        id: inspectorLoader
        active: root.showHudPanels
        visible: active
        anchors {
            right: parent.right
            rightMargin: Math.max(10, Math.min(18, Math.round(root.hudWidth * 0.012)))
            top: parent.top
            topMargin: Math.max(10, Math.round((root.hudHeight - (hintBarLoader.height + 20) - height) / 2))
        }
        sourceComponent: Component {
            InspectorPanel {
                stateRef: root.stateRef
                underLayer: root.underLayer
                wallpaperItem: root.wallpaperItem
                wallpaperPath: root.wallpaperPath
                screenWidth: root.hudWidth
                screenHeight: root.hudHeight
                screenName: root.screenName
                isGlobalParallaxEnabled: root.isGlobalParallaxEnabled
            }
        }
    }

    // 5. Barra Inferior de Hints / Dock (solo pantalla primaria)
    Loader {
        id: hintBarLoader
        active: root.showHudPanels
        visible: active
        anchors {
            horizontalCenter: parent.horizontalCenter
            bottom: parent.bottom
            bottomMargin: Math.max(8, Math.min(12, Math.round(root.hudHeight * 0.012)))
        }
        sourceComponent: Component {
            BottomHintBar {
                stateRef: root.stateRef
                underLayer: root.underLayer
                wallpaperItem: root.wallpaperItem
                wallpaperPath: root.wallpaperPath
                screenWidth: root.hudWidth
                screenHeight: root.hudHeight
                hudWidth: root.hudWidth
                hudHeight: root.hudHeight
                isParallaxPreviewEnabled: (root.stateRef && root.stateRef.parallaxPreviewEnabled !== undefined) ? root.stateRef.parallaxPreviewEnabled : root.isParallaxPreviewEnabled
            }
        }
    }

    // 5b. Popover Flotante: Añadir Widget (perezoso)
    Loader {
        id: addWidgetPopoverLoader
        anchors.fill: parent
        z: 9500
        active: root.showHudPanels && !!(root.stateRef && root.stateRef.addWidgetPopoverOpen && root.stateRef.hudVisible)
        visible: active
        sourceComponent: Component {
            AddWidgetPopover {
                stateRef: root.stateRef
                anchorPanel: layersPanelLoader
                screenWidth: root.hudWidth
                screenHeight: root.hudHeight
            }
        }
    }

    // 5c. Studio Flotante de Expresiones [fx] (perezoso)
    Loader {
        id: fxBuilderLoader
        anchors.fill: parent
        z: 9600
        active: root.showHudPanels && !!(root.stateRef && root.stateRef.fxBuilderOpen && root.stateRef.hudVisible)
        visible: active
        sourceComponent: Component {
            ExpressionBuilderPopover {
                stateRef: root.stateRef
                anchorPanel: inspectorLoader
                screenWidth: root.hudWidth
                screenHeight: root.hudHeight
            }
        }
    }

    // 5d. Modal de Atajos de Teclado (?) (perezoso)
    Loader {
        id: shortcutsModalLoader
        anchors.fill: parent
        z: 9800
        active: root.showHudPanels && !!(root.stateRef && root.stateRef.shortcutsModalOpen && root.stateRef.hudVisible)
        visible: active
        sourceComponent: Component {
            ShortcutsOverlayModal {
                stateRef: root.stateRef
                screenWidth: root.hudWidth
                screenHeight: root.hudHeight
            }
        }
    }

    // 6. Menú Contextual In-Canvas (solo pantalla primaria)
    Loader {
        id: canvasContextMenuLoader
        anchors.fill: parent
        z: 9999
        active: root.showHudPanels
        visible: active
        sourceComponent: Component {
            CanvasContextMenu {
                stateRef: root.stateRef
                screenWidth: root.hudWidth
                screenHeight: root.hudHeight
            }
        }
    }

    // 7. Lightbox de Previsualización de Máscara de Profundidad Ampliada (perezoso)
    Loader {
        id: maskLightboxModalLoader
        anchors.fill: parent
        z: 9900
        active: root.showHudPanels && !!(root.stateRef && root.stateRef.maskLightboxVisible)
        visible: active
        sourceComponent: Component {
            MaskLightboxModal {
                stateRef: root.stateRef
            }
        }
    }

    // 8. Toast HUD Flotante de Notificaciones (Deshacer, Rehacer, Guardar, Avisos)
    Rectangle {
        id: toastHud
        readonly property bool showToast: !!(root.showHudPanels && root.stateRef && root.stateRef.saveFeedback && root.stateRef.saveMsg)
        readonly property string msg: (root.stateRef && root.stateRef.saveMsg) ? root.stateRef.saveMsg : ""
        readonly property string feedbackType: (root.stateRef && root.stateRef.saveFeedbackType) ? root.stateRef.saveFeedbackType : "info"
        readonly property bool isUndo: feedbackType === "undo"
        readonly property bool isRedo: feedbackType === "redo"
        readonly property bool isWarn: feedbackType === "warn" || msg.indexOf(I18n.t("lockscreen.editor.hud.error", "Error")) !== -1 || msg.indexOf("Error") !== -1

        anchors.horizontalCenter: parent.horizontalCenter
        y: showToast ? 24 : 10
        visible: root.showHudPanels && opacity > 0.001
        opacity: showToast ? 1.0 : 0.0
        implicitWidth: toastRow.implicitWidth + 28
        height: 32
        radius: 16
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.08, 0.94)
        border.color: isWarn ? Theme.warning : (isUndo || isRedo ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.18))
        border.width: 1
        z: 9000

        layer.enabled: toastHud.visible && !GamemodeService.gamemodeActive
        layer.effect: MultiEffect {
            shadowEnabled: !GamemodeService.gamemodeActive
            shadowColor: "#80000000"
            shadowBlur: 0.6
            shadowVerticalOffset: 6
        }

        Behavior on y {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
        }
        Behavior on opacity {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
        }

        Row {
            id: toastRow
            anchors.centerIn: parent
            spacing: 8

            Image {
                id: toastIcon
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 14
                sourceSize: Qt.size(14, 14)
                fillMode: Image.PreserveAspectFit
                source: toastHud.isUndo
                    ? (Theme.iconsPath + "undo.svg")
                    : (toastHud.isRedo
                        ? (Theme.iconsPath + "redo.svg")
                        : (toastHud.isWarn ? (Theme.iconsPath + "alert.svg") : (Theme.iconsPath + "info.svg")))
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: toastHud.isWarn ? Theme.warning : Theme.accent
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: toastHud.msg
                color: toastHud.isWarn ? Theme.warning : Theme.text
                font { family: Theme.fontFamily; pixelSize: 12; bold: true }
            }
        }
    }
}
