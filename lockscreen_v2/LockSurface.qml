import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import quickshell 1.0
import "widgets"
import "editor"

Item {
    id: root

    required property var screen
    required property var context
    property bool isEditMode: false
    property bool isTestMode: false

    readonly property string screenName: root.screen ? root.screen.name : ""

    // ── Resolucción Reactiva del Wallpaper ──────────────────────────────────
    readonly property string monitorCachePath: (screenName !== "") ? (Quickshell.env("HOME") + "/.cache/qs-wallpaper/current_" + screenName) : cachePath
    readonly property string cachePath: Quickshell.env("HOME") + "/.cache/qs-wallpaper/current"

    FileView {
        id: monitorCacheFile
        path: root.monitorCachePath
        preload: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }

    FileView {
        id: defaultCacheFile
        path: root.cachePath
        preload: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }

    readonly property string monitorWallpaperPath: {
        var p = ""
        try { p = monitorCacheFile.text().trim() } catch(e) {}
        if (!p || p === "") {
            if (screenName !== "") {
                p = WallpaperConfig.getWallpaperForMonitor(screenName) || ""
            }
        }
        if (!p || p === "") {
            try { p = defaultCacheFile.text().trim() } catch(e) {}
        }
        if (!p || p === "") return ""
        return (p.indexOf("://") === -1 && p.indexOf("/") === 0) ? ("file://" + p) : p
    }

    // ── Parallax y Dinámica de Workspaces (Idéntico al original) ─────────────
    readonly property var _monitor: HyprlandEvents.getMonitor(screen)
    readonly property var _focusedWs: Hyprland.focusedWorkspace
    readonly property var _activeWs: _monitor ? _monitor.activeWorkspace : null
    readonly property int _wsTrigger: ((_focusedWs ? _focusedWs.id : 0) | ((_activeWs ? _activeWs.id : 0) << 16))

    readonly property bool isParallaxEnabled: Theme.animationsEnabled && WallpaperConfig.isParallaxEnabledFor(root.screenName)
    readonly property int zoomPercent: WallpaperConfig.getZoomForMonitor(root.screenName)

    readonly property real workspaceFrac: {
        var _t = _wsTrigger
        if (!isParallaxEnabled) return 0
        return HyprlandEvents.getWorkspaceFraction(screen, 10)
    }

    readonly property real sWidth: (screen && screen.width > 0) ? screen.width : (root.width > 0 ? root.width : 1920)
    readonly property real sHeight: (screen && screen.height > 0) ? screen.height : (root.height > 0 ? root.height : 1080)

    readonly property bool isMultiScreen: (Quickshell.screens ? Quickshell.screens.length : 1) > 1
    readonly property bool isActiveScreen: !isMultiScreen || (context && context.activeScreen === screen)

    Rectangle {
        anchors.fill: parent
        color: "black"
        z: -1
    }

    // Instancia del estado del editor
    EditorState {
        id: editorState
        screenWidth: root.sWidth
        screenHeight: root.sHeight
    }

    // Cambio automático de pantalla activa al pasar el puntero del mouse
    HoverHandler {
        id: surfaceHover
        onHoveredChanged: {
            if (hovered && root.screen && root.context && root.context.activeScreen !== root.screen) {
                root.context.activeScreen = root.screen
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // CAPA 0: FONDO DE PANTALLA CON PARALLAX Y ESCALADO ORIGINAL
    // ─────────────────────────────────────────────────────────────────────────
    Image {
        id: wallpaper
        source: root.monitorWallpaperPath
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(Math.ceil(root.sWidth * 1.15), Math.ceil(root.sHeight * 1.15))
        smooth: true
        asynchronous: false

        readonly property real _imgW: sourceSize.width  > 0 ? sourceSize.width  : (implicitWidth  > 0 ? implicitWidth  : 0)
        readonly property real _imgH: sourceSize.height > 0 ? sourceSize.height : (implicitHeight > 0 ? implicitHeight : 0)

        readonly property real _minScale: {
            if (_imgW <= 0 || _imgH <= 0) return 1
            return Math.max(root.sWidth / _imgW, root.sHeight / _imgH)
        }
        readonly property real _zoomMul: root.isParallaxEnabled ? (root.zoomPercent / 100.0) : 1.0
        readonly property real _parallaxFactor: root.isParallaxEnabled ? 1.1 : 1.0
        readonly property real _finalScale: _minScale * _zoomMul * _parallaxFactor

        width:  _imgW > 0 ? Math.ceil(_imgW * _finalScale) : Math.ceil(root.sWidth  * 1.1)
        height: _imgH > 0 ? Math.ceil(_imgH * _finalScale) : Math.ceil(root.sHeight * 1.1)

        property bool useVertical: {
            if (!root.isParallaxEnabled) return false
            if (WallpaperConfig.autoVertical) {
                return _imgW > 0 && _imgH > _imgW
            }
            return WallpaperConfig.direction === "vertical"
        }

        readonly property real _totalPxX: Math.max(0, width  - root.sWidth)
        readonly property real _totalPxY: Math.max(0, height - root.sHeight)
        readonly property real _centerX: -(width - root.sWidth) / 2
        readonly property real _centerY: -(height - root.sHeight) / 2

        property real _parX: {
            if (!root.isParallaxEnabled || useVertical) return 0
            var sign = WallpaperConfig.reverseDirection ? 1 : -1
            return sign * root.workspaceFrac
        }
        property real _parY: {
            if (!root.isParallaxEnabled || !useVertical) return 0
            var sign = WallpaperConfig.reverseDirection ? 1 : -1
            return sign * root.workspaceFrac
        }

        x: _centerX + _parX * _totalPxX
        y: _centerY + _parY * _totalPxY

        property bool skipAnim: true
        Timer {
            id: animEnableTimer
            interval: 350
            running: true
            repeat: false
            onTriggered: wallpaper.skipAnim = false
        }

        Behavior on x {
            enabled: Theme.animationsEnabled && !wallpaper.skipAnim
            NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
        }
        Behavior on y {
            enabled: Theme.animationsEnabled && !wallpaper.skipAnim
            NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // CAPAS DE ELEMENTOS (MULTI-OBJETOS DINÁMICOS - CAPA Z: 1)
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        id: objectsLayer
        anchors.fill: parent
        z: 1

        Repeater {
            id: objectsRepeater
            model: editorState.objects

            delegate: Item {
                id: itemContainer
                required property var modelData
                required property int index
                anchors.fill: parent
                z: modelData.zIndex ?? (index + 1)
                // Objetos con isMask no se renderizan como capa propia (sólo actúan como stencil de su target)
                visible: modelData.visible !== false && modelData.type !== "group" && !(modelData.isMask === true)

                readonly property var activeMaskObj: {
                    for (var i = 0; i < editorState.objects.length; i++) {
                        var o = editorState.objects[i]
                        if (o.isMask === true && o.maskTargetId === itemContainer.modelData.id && o.visible !== false) return o
                    }
                    return null
                }
                readonly property bool hasActiveMask: activeMaskObj !== null

                // Contenido base del objeto – necesita layer para que MultiEffect pueda usarlo como source
                Loader {
                    id: itemLoader
                    anchors.fill: parent
                    sourceComponent: itemContainer.modelData.type === "shape" ? shapeComp : clockComp
                    // layer habilitado sólo cuando hay máscara activa sobre este item
                    layer.enabled: itemContainer.hasActiveMask
                    layer.smooth: true
                }

                // Stencil de Máscara (se renderiza offscreen para ser usado por MultiEffect)
                Loader {
                    id: maskStencilLoader
                    anchors.fill: parent
                    visible: false
                    active: itemContainer.hasActiveMask
                    layer.enabled: itemContainer.hasActiveMask
                    layer.smooth: true
                    sourceComponent: (itemContainer.activeMaskObj && itemContainer.activeMaskObj.type === "shape") ? maskShapeComp : maskClockComp
                }

                // Efecto de Recorte Dinámico (iOS Depth Effect / Cutout)
                MultiEffect {
                    anchors.fill: parent
                    visible: itemContainer.hasActiveMask
                    source: itemLoader
                    maskSource: maskStencilLoader
                    maskEnabled: true
                    maskInverted: itemContainer.activeMaskObj ? (itemContainer.activeMaskObj.maskMode === "cutout") : true
                }

                Component {
                    id: shapeComp
                    EditableShape {
                        shapeData: itemContainer.modelData
                        stateRef: editorState
                        wallpaperItem: wallpaper
                        wallpaperPath: root.monitorWallpaperPath
                        screenWidth: root.sWidth
                        screenHeight: root.sHeight
                        wallpaperParallaxX: wallpaper.x - wallpaper._centerX
                        wallpaperParallaxY: wallpaper.y - wallpaper._centerY
                    }
                }

                Component {
                    id: clockComp
                    EditableClock {
                        clockData: itemContainer.modelData
                        stateRef: editorState
                        wallpaperItem: wallpaper
                        wallpaperPath: root.monitorWallpaperPath
                        screenWidth: root.sWidth
                        screenHeight: root.sHeight
                        wallpaperParallaxX: wallpaper.x - wallpaper._centerX
                        wallpaperParallaxY: wallpaper.y - wallpaper._centerY
                    }
                }

                Component {
                    id: maskShapeComp
                    EditableShape {
                        shapeData: itemContainer.activeMaskObj
                        stateRef: editorState
                        wallpaperItem: wallpaper
                        wallpaperPath: root.monitorWallpaperPath
                        screenWidth: root.sWidth
                        screenHeight: root.sHeight
                        wallpaperParallaxX: wallpaper.x - wallpaper._centerX
                        wallpaperParallaxY: wallpaper.y - wallpaper._centerY
                    }
                }

                Component {
                    id: maskClockComp
                    EditableClock {
                        clockData: itemContainer.activeMaskObj
                        stateRef: editorState
                        wallpaperItem: wallpaper
                        wallpaperPath: root.monitorWallpaperPath
                        screenWidth: root.sWidth
                        screenHeight: root.sHeight
                        wallpaperParallaxX: wallpaper.x - wallpaper._centerX
                        wallpaperParallaxY: wallpaper.y - wallpaper._centerY
                    }
                }
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // SUITE DEL EDITOR VISUAL (SUPERIOR Z: 1000 - SIEMPRE POR ENCIMA DE OBJETOS)
    // ─────────────────────────────────────────────────────────────────────────
    Loader {
        id: editorLoader
        anchors.fill: parent
        active: root.isEditMode
        z: 1000
        sourceComponent: EditorOverlay {
            stateRef: editorState
            underLayer: wallpaper
            wallpaperItem: wallpaper
            wallpaperPath: root.monitorWallpaperPath
            screenWidth: root.sWidth
            screenHeight: root.sHeight
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // CAPTURA DE TECLADO / CONTRASEÑA Y ATAJOS
    // ─────────────────────────────────────────────────────────────────────────
    TextInput {
        id: hiddenPasswordInput
        visible: true
        opacity: 0
        width: 1
        height: 1
        anchors.centerIn: parent
        echoMode: TextInput.Password
        focus: root.isActiveScreen
        enabled: root.context ? !root.context.unlockInProgress : false

        onTextChanged: {
            if (root.context) {
                root.context.currentText = text
            }
        }

        onAccepted: {
            if (root.context) {
                root.context.tryUnlock()
            }
        }

        Keys.onPressed: (event) => {
            editorState.shiftPressed = !!(event.modifiers & Qt.ShiftModifier)
            editorState.ctrlPressed = !!(event.modifiers & Qt.ControlModifier)

            if (event.key === Qt.Key_Escape) {
                if (root.isTestMode) {
                    Qt.quit()
                } else {
                    hiddenPasswordInput.text = ""
                    if (root.context) {
                        root.context.currentText = ""
                    }
                }
                event.accepted = true
                return
            }

            if (root.isEditMode) {
                if (event.key === Qt.Key_H) {
                    editorState.hudVisible = !editorState.hudVisible
                    if (!editorState.hudVisible) {
                        hiddenPasswordInput.forceActiveFocus()
                    }
                    event.accepted = true
                    return
                }
                if (event.key === Qt.Key_L) {
                    editorState.layersPanelVisible = !editorState.layersPanelVisible
                    event.accepted = true
                    return
                }
                if (event.key === Qt.Key_P) {
                    editorState.panelVisible = !editorState.panelVisible
                    event.accepted = true
                    return
                }
                if (event.key === Qt.Key_G) {
                    editorState.guidelinesVisible = !editorState.guidelinesVisible
                    event.accepted = true
                    return
                }
                if (event.key === Qt.Key_R) {
                    editorState.resetTransform()
                    event.accepted = true
                    return
                }
            }
        }

        Keys.onReleased: (event) => {
            editorState.shiftPressed = !!(event.modifiers & Qt.ShiftModifier)
            editorState.ctrlPressed = !!(event.modifiers & Qt.ControlModifier)
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // FEEDBACK VISUAL DE INTENTO DE DESBLOQUEO (MODO NORMAL / TEST)
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        anchors.fill: parent
        visible: !root.isEditMode

        Rectangle {
            anchors.centerIn: parent
            width: 48
            height: 48
            radius: 24
            color: "transparent"
            border.color: (root.context && root.context.unlockFailed) ? "#ff5555" : ((root.context && root.context.unlockInProgress) ? "#ffff55" : "transparent")
            border.width: 2
            opacity: (root.context && (root.context.unlockFailed || root.context.unlockInProgress)) ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation { duration: 180 }
            }

            transform: Translate {
                id: shakeTranslate
                x: 0
            }

            SequentialAnimation {
                id: shakeAnimation
                running: (root.context && root.context.unlockFailed) ? true : false
                loops: 2
                NumberAnimation { target: shakeTranslate; property: "x"; from: 0; to: -10; duration: 40; easing.type: Easing.InOutQuad }
                NumberAnimation { target: shakeTranslate; property: "x"; from: -10; to: 10; duration: 40; easing.type: Easing.InOutQuad }
                NumberAnimation { target: shakeTranslate; property: "x"; from: 10; to: 0; duration: 40; easing.type: Easing.InOutQuad }
            }
        }

        Row {
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: 80
            }
            spacing: 8
            visible: root.context && root.context.currentText && root.context.currentText.length > 0 && !root.context.unlockInProgress

            Repeater {
                model: (root.context && root.context.currentText) ? Math.min(root.context.currentText.length, 24) : 0
                Rectangle {
                    width: 10
                    height: 10
                    radius: 5
                    color: Theme.accent
                }
            }
        }
    }
}
