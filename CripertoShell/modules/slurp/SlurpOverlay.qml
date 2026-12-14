import QtQuick
import QtQuick.Shapes 1.15
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

Item {
    id: root

    property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || ("/run/user/" + (Quickshell.env("UID") || "1000"))
    property var imagePaths: ({})
    property color bgColor: "#000000"
    property real bgOpacity: 0.6
    property color borderColor: "#ffffff"
    property color bubbleColor: "#1a1a1a"
    property color textColor: "#ffffff"
    property string fontFamily: "Google Sans"
    property int fontSize: 14
    property bool showMagnifier: true
    property bool animationsEnabled: true

    property bool _finished: false
    property bool _destroyed: false
    property bool _closingOnInput: false
    property int _pendingCancelKey: 0
    property bool _pendingRightCancel: false

    signal selectionFinished(string result)
    signal cancelled()

    Timer {
        id: cancelReleaseFallbackTimer
        interval: 1200
        repeat: false
        onTriggered: {
            if (!root._destroyed && !root._finished) {
                root.cancel();
            }
        }
    }

    function getScreenshotPath(monName) {
        if (root.imagePaths && root.imagePaths[monName]) {
            var p = String(root.imagePaths[monName]);
            return p.indexOf("file://") === 0 ? p : ("file://" + p);
        }
        return "file://" + root.runtimeDir + "/qs_screengrab_" + monName + ".png";
    }

    function cancel() {
        if (root._finished || root._destroyed) return;
        root._finished = true;
        root._closingOnInput = true;
        cancelReleaseFallbackTimer.stop();
        if (activeWinProc.running) activeWinProc.running = false;
        root.cancelled();
    }

    // Proceso asíncrono para capturar la ventana activa de Hyprland en clic puntual
    Process {
        id: activeWinProc
        property string targetMon: ""
        property bool _emitted: false
        command: ["hyprctl", "activewindow", "-j"]
        running: false
        onStarted: _emitted = false
        stdout: StdioCollector {
            onStreamFinished: {
                if (root._destroyed) return;
                var emitted = false;
                try {
                    var data = JSON.parse(text);
                    if (data && data.at && data.size && data.at.length >= 2 && data.size.length >= 2) {
                        var x = data.at[0];
                        var y = data.at[1];
                        var w = data.size[0];
                        var h = data.size[1];
                        if (w > 0 && h > 0) {
                            emitted = true;
                            activeWinProc._emitted = true;
                            root.selectionFinished("WIN:" + (activeWinProc.targetMon || "") + " " + x + "," + y + " " + w + "x" + h);
                        }
                    }
                } catch (e) {}
                if (!emitted) {
                    activeWinProc._emitted = true;
                    root.cancelled();
                }
            }
        }
        onExited: {
            if (!root._destroyed && !activeWinProc._emitted) {
                activeWinProc._emitted = true;
                root.cancelled();
            }
        }
    }

    function handleSelectionFinished(monName, relX, relY, w, h) {
        if (root._finished || root._destroyed) return;
        root._finished = true;
        if (w < 5 && h < 5) {
            activeWinProc.targetMon = monName;
            activeWinProc.running = true;
        } else {
            root.selectionFinished(monName + " " + Math.round(relX) + "," + Math.round(relY) + " " + Math.round(w) + "x" + Math.round(h));
        }
    }

    Variants {
        model: (Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens : []

        Scope {
            id: screenScope
            required property ShellScreen modelData

            PanelWindow {
                id: win
                screen: screenScope.modelData
                visible: screenshotBuffer.status === Image.Ready
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
                // Evita la regla de blur `qs-.*` en Hyprland sobre una captura opaca a pantalla completa
                WlrLayershell.namespace: "slurp-overlay"
                exclusionMode: ExclusionMode.Ignore
                anchors { top: true; bottom: true; left: true; right: true }
                color: "transparent"

                property bool drawing: false
                property real startX: 0
                property real startY: 0
                property real curX: 0
                property real curY: 0

                readonly property real rectX: Math.min(startX, curX)
                readonly property real rectY: Math.min(startY, curY)
                readonly property real rectW: Math.abs(curX - startX)
                readonly property real rectH: Math.abs(curY - startY)

                readonly property bool isSmall: rectW <= 47 || rectH <= 47
                readonly property real currentRadius: isSmall ? 0 : 12

                onVisibleChanged: {
                    if (visible) keyGrabber.forceActiveFocus();
                }

                Item {
                    id: keyGrabber
                    focus: true
                    anchors.fill: parent
                    Component.onCompleted: forceActiveFocus()

                    Keys.onPressed: (event) => {
                        if (event.key === Qt.Key_Escape || event.key === Qt.Key_Q) {
                            event.accepted = true;
                            if (!event.isAutoRepeat && !root._closingOnInput && !root._finished) {
                                root._pendingCancelKey = event.key;
                                root._closingOnInput = true;
                                win.drawing = false;
                                cancelReleaseFallbackTimer.restart();
                            }
                        }
                    }

                    Keys.onReleased: (event) => {
                        if (root._closingOnInput && !event.isAutoRepeat && (event.key === root._pendingCancelKey || event.key === Qt.Key_Escape || event.key === Qt.Key_Q)) {
                            event.accepted = true;
                            cancelReleaseFallbackTimer.stop();
                            root.cancel();
                        }
                    }
                }

                Item {
                    id: visualContent
                    anchors.fill: parent
                    visible: !root._closingOnInput

                // Decodificación única del buffer congelado por monitor
                Image {
                    id: screenshotBuffer
                    source: screenScope.modelData ? root.getScreenshotPath(screenScope.modelData.name) : ""
                    cache: false
                    asynchronous: false
                    fillMode: Image.Stretch
                    anchors.fill: parent

                    onStatusChanged: {
                        if (status === Image.Ready) {
                            if (root.animationsEnabled) {
                                fadeInAnim.start();
                            } else {
                                overlayBg.opacity = root.bgOpacity;
                            }
                            if (mouseArea.containsMouse) {
                                magnifier.syncInitialPos();
                            }
                        } else if (status === Image.Error) {
                            root.cancel();
                        }
                    }
                }

                Rectangle {
                    id: overlayBg
                    anchors.fill: parent
                    color: root.bgColor
                    opacity: 0.0

                    NumberAnimation on opacity {
                        id: fadeInAnim
                        from: 0.0
                        to: root.bgOpacity
                        duration: 100
                        easing.type: Easing.OutCubic
                        running: false
                    }
                }

                // Reutiliza la textura ya decodificada de screenshotBuffer sin leer el archivo dos veces
                ClippingRectangle {
                    id: selectionCutout
                    x: win.rectX
                    y: win.rectY
                    width: win.rectW
                    height: win.rectH
                    visible: win.drawing && win.rectW > 0 && win.rectH > 0
                    radius: win.currentRadius
                    clip: true
                    color: "transparent"
                    border.width: 0

                    ShaderEffectSource {
                        id: brightScreenshot
                        anchors.fill: parent
                        live: selectionCutout.visible
                        sourceItem: screenshotBuffer
                        sourceRect: Qt.rect(selectionCutout.x, selectionCutout.y, selectionCutout.width, selectionCutout.height)
                    }
                }

                Item {
                    id: selectionRect
                    x: win.rectX
                    y: win.rectY
                    width: win.rectW
                    height: win.rectH
                    visible: win.drawing

                    readonly property real pillLen: 6
                    readonly property real pillSpacing: 6
                    readonly property real pillThickness: 4
                    readonly property color borderColor: root.borderColor
                    readonly property real bracketSize: 24
                    readonly property real bracketThick: 4

                    Rectangle {
                        id: unifiedSquare
                        anchors.fill: parent
                        color: "transparent"
                        border.color: selectionRect.borderColor
                        border.width: selectionRect.pillThickness
                        radius: win.currentRadius
                        visible: win.isSmall
                    }

                    Item {
                        id: detailedUI
                        anchors.fill: parent
                        visible: !win.isSmall

                        Shape {
                            id: dashedBorderShape
                            anchors.fill: parent

                            ShapePath {
                                strokeColor: selectionRect.borderColor
                                strokeWidth: selectionRect.pillThickness
                                strokeStyle: ShapePath.DashLine
                                dashPattern: [selectionRect.pillLen, selectionRect.pillSpacing]
                                fillColor: "transparent"
                                capStyle: ShapePath.FlatCap
                                startX: selectionRect.bracketSize + selectionRect.pillSpacing
                                startY: selectionRect.pillThickness / 2
                                PathLine { x: dashedBorderShape.width - (selectionRect.bracketSize + selectionRect.pillSpacing); y: selectionRect.pillThickness / 2 }
                            }

                            ShapePath {
                                strokeColor: selectionRect.borderColor
                                strokeWidth: selectionRect.pillThickness
                                strokeStyle: ShapePath.DashLine
                                dashPattern: [selectionRect.pillLen, selectionRect.pillSpacing]
                                fillColor: "transparent"
                                capStyle: ShapePath.FlatCap
                                startX: selectionRect.bracketSize + selectionRect.pillSpacing
                                startY: dashedBorderShape.height - selectionRect.pillThickness / 2
                                PathLine { x: dashedBorderShape.width - (selectionRect.bracketSize + selectionRect.pillSpacing); y: dashedBorderShape.height - selectionRect.pillThickness / 2 }
                            }

                            ShapePath {
                                strokeColor: selectionRect.borderColor
                                strokeWidth: selectionRect.pillThickness
                                strokeStyle: ShapePath.DashLine
                                dashPattern: [selectionRect.pillLen, selectionRect.pillSpacing]
                                fillColor: "transparent"
                                capStyle: ShapePath.FlatCap
                                startX: selectionRect.pillThickness / 2
                                startY: selectionRect.bracketSize + selectionRect.pillSpacing
                                PathLine { x: selectionRect.pillThickness / 2; y: dashedBorderShape.height - (selectionRect.bracketSize + selectionRect.pillSpacing) }
                            }

                            ShapePath {
                                strokeColor: selectionRect.borderColor
                                strokeWidth: selectionRect.pillThickness
                                strokeStyle: ShapePath.DashLine
                                dashPattern: [selectionRect.pillLen, selectionRect.pillSpacing]
                                fillColor: "transparent"
                                capStyle: ShapePath.FlatCap
                                startX: dashedBorderShape.width - selectionRect.pillThickness / 2
                                startY: selectionRect.bracketSize + selectionRect.pillSpacing
                                PathLine { x: dashedBorderShape.width - selectionRect.pillThickness / 2; y: dashedBorderShape.height - (selectionRect.bracketSize + selectionRect.pillSpacing) }
                            }
                        }

                        Item {
                            width: selectionRect.bracketSize; height: selectionRect.bracketSize
                            anchors.top: parent.top; anchors.left: parent.left
                            Rectangle {
                                height: selectionRect.bracketThick
                                anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                                color: selectionRect.borderColor
                            }
                            Rectangle {
                                width: selectionRect.bracketThick
                                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                                color: selectionRect.borderColor
                            }
                        }

                        Item {
                            width: selectionRect.bracketSize; height: selectionRect.bracketSize
                            anchors.top: parent.top; anchors.right: parent.right
                            Rectangle {
                                height: selectionRect.bracketThick
                                anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                                color: selectionRect.borderColor
                            }
                            Rectangle {
                                width: selectionRect.bracketThick
                                anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
                                color: selectionRect.borderColor
                            }
                        }

                        Item {
                            width: selectionRect.bracketSize; height: selectionRect.bracketSize
                            anchors.bottom: parent.bottom; anchors.left: parent.left
                            Rectangle {
                                height: selectionRect.bracketThick
                                anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right
                                color: selectionRect.borderColor
                            }
                            Rectangle {
                                width: selectionRect.bracketThick
                                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                                color: selectionRect.borderColor
                            }
                        }

                        Item {
                            width: selectionRect.bracketSize; height: selectionRect.bracketSize
                            anchors.bottom: parent.bottom; anchors.right: parent.right
                            Rectangle {
                                height: selectionRect.bracketThick
                                anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right
                                color: selectionRect.borderColor
                            }
                            Rectangle {
                                width: selectionRect.bracketThick
                                anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
                                color: selectionRect.borderColor
                            }
                        }
                    }
                }

                Rectangle {
                    id: resolutionBubble
                    visible: win.drawing

                    width: resText.width + 20
                    height: resText.height + 10
                    radius: 8

                    color: Qt.rgba(root.bubbleColor.r, root.bubbleColor.g, root.bubbleColor.b, 0.9)
                    border.color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.15)
                    border.width: 1

                    readonly property real preferredX: win.rectX + (win.rectW - width) / 2
                    readonly property real preferredY: win.rectY + win.rectH + 10

                    readonly property real targetY: {
                        if (preferredY + height + 10 > win.height) {
                            if (win.rectY - height - 10 >= 10) {
                                return win.rectY - height - 10;
                            }
                            return win.rectY + win.rectH - height - 10;
                        }
                        return preferredY;
                    }

                    x: Math.max(10, Math.min(preferredX, win.width - width - 10))
                    y: targetY

                    Behavior on y {
                        enabled: root.animationsEnabled && (Math.abs(resolutionBubble.targetY - resolutionBubble.y) > 50)
                        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                    }

                    Text {
                        id: resText
                        anchors.centerIn: parent
                        text: Math.round(win.rectW) + " x " + Math.round(win.rectH)
                        font.family: root.fontFamily
                        font.pixelSize: root.fontSize
                        font.bold: true
                        color: root.textColor
                    }
                }

                ClippingRectangle {
                    id: magnifier
                    width: 120
                    height: 120
                    radius: 12
                    clip: true
                    visible: root.showMagnifier && mouseArea.containsMouse && screenshotBuffer.status === Image.Ready && magnifier._hasCursorPos

                    color: "transparent"
                    border.width: 2
                    border.color: Qt.rgba(root.borderColor.r, root.borderColor.g, root.borderColor.b, 0.45)

                    property bool _hasCursorPos: false
                    property bool _posReady: false
                    property real zoomScale: 0.0

                    function syncInitialPos() {
                        if (root._destroyed || !mouseArea.containsMouse) return;
                        if (!magnifier._hasCursorPos) {
                            magnifier._posReady = false;
                            magnifier.zoomScale = root.animationsEnabled ? 0.0 : 1.0;
                            magnifier._hasCursorPos = true;
                            Qt.callLater(function() {
                                if (!root._destroyed && mouseArea.containsMouse && magnifier._hasCursorPos) {
                                    magnifier._posReady = true;
                                    magnifier.zoomScale = 1.0;
                                }
                            });
                        }
                    }

                    function resetPos() {
                        magnifier._posReady = false;
                        magnifier._hasCursorPos = false;
                        magnifier.zoomScale = 0.0;
                    }

                    readonly property real posX: mouseArea.mouseX + 25
                    readonly property real posY: mouseArea.mouseY - height - 25

                    readonly property real targetX: (posX + width + 10 > win.width) ? mouseArea.mouseX - width - 25 : Math.max(10, posX)
                    readonly property real targetY: (posY < 10) ? mouseArea.mouseY + 25 : posY

                    x: targetX
                    y: targetY
                    opacity: root.animationsEnabled ? Math.min(1.0, magnifier.zoomScale * 4.0) : 1.0

                    // Crece radialmente desde la posición exacta del cursor (0 -> 1) sin distorsionar layout ni FBO
                    transform: Scale {
                        origin.x: mouseArea.mouseX - magnifier.x
                        origin.y: mouseArea.mouseY - magnifier.y
                        xScale: magnifier.zoomScale
                        yScale: magnifier.zoomScale
                    }

                    Behavior on zoomScale {
                        enabled: root.animationsEnabled && magnifier._posReady
                        SpringAnimation {
                            spring: 10.0
                            damping: 0.65
                            mass: 1.0
                            epsilon: 0.005
                        }
                    }

                    Behavior on x {
                        enabled: root.animationsEnabled && magnifier._posReady && (Math.abs(magnifier.targetX - magnifier.x) > 50)
                        SpringAnimation {
                            spring: 10.0
                            damping: 0.65
                            mass: 1.0
                            epsilon: 0.25
                        }
                    }

                    Behavior on y {
                        enabled: root.animationsEnabled && magnifier._posReady && (Math.abs(magnifier.targetY - magnifier.y) > 50)
                        SpringAnimation {
                            spring: 10.0
                            damping: 0.65
                            mass: 1.0
                            epsilon: 0.25
                        }
                    }

                    ShaderEffectSource {
                        id: zoomSource
                        anchors.fill: parent
                        live: magnifier.visible
                        sourceItem: screenshotBuffer
                        sourceRect: Qt.rect(mouseArea.mouseX - 15, mouseArea.mouseY - 15, 30, 30)
                    }

                    Rectangle {
                        width: parent.width; height: 1
                        color: Qt.rgba(root.borderColor.r, root.borderColor.g, root.borderColor.b, 0.6)
                        anchors.centerIn: parent
                    }
                    Rectangle {
                        width: 1; height: parent.height
                        color: Qt.rgba(root.borderColor.r, root.borderColor.g, root.borderColor.b, 0.6)
                        anchors.centerIn: parent
                    }
                }
                } // visualContent

                MouseArea {
                    id: mouseArea
                    anchors.fill: parent
                    enabled: !root._finished
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: root._closingOnInput ? Qt.ArrowCursor : Qt.CrossCursor

                    onEntered: {
                        if (!root._closingOnInput) magnifier.syncInitialPos();
                    }

                    onExited: {
                        magnifier.resetPos();
                    }

                    onPressed: (mouse) => {
                        if (root._closingOnInput || root._finished) return;
                        if (mouse.button === Qt.RightButton) {
                            root._pendingRightCancel = true;
                            root._closingOnInput = true;
                            win.drawing = false;
                            cancelReleaseFallbackTimer.restart();
                            return;
                        }
                        if (!magnifier._hasCursorPos) {
                            magnifier.syncInitialPos();
                        }
                        win.drawing = true;
                        win.startX = mouse.x;
                        win.startY = mouse.y;
                        win.curX = mouse.x;
                        win.curY = mouse.y;
                    }

                    onPositionChanged: (mouse) => {
                        if (!root._closingOnInput && !magnifier._hasCursorPos && mouseArea.containsMouse) {
                            magnifier.syncInitialPos();
                        }
                        if (win.drawing) {
                            win.curX = Math.max(0, Math.min(mouse.x, win.width));
                            win.curY = Math.max(0, Math.min(mouse.y, win.height));
                        }
                    }

                    onReleased: (mouse) => {
                        if (mouse.button === Qt.RightButton && root._pendingRightCancel) {
                            cancelReleaseFallbackTimer.stop();
                            root.cancel();
                            return;
                        }
                        if (win.drawing && mouse.button === Qt.LeftButton) {
                            win.drawing = false;
                            root.handleSelectionFinished(
                                screenScope.modelData.name,
                                win.rectX,
                                win.rectY,
                                win.rectW,
                                win.rectH
                            );
                        }
                    }
                }
            }
        }
    }

    Component.onCompleted: {
        if (!Quickshell.screens || Quickshell.screens.length === 0) {
            root.cancel();
        }
    }

    Component.onDestruction: {
        root._destroyed = true;
        cancelReleaseFallbackTimer.stop();
        if (activeWinProc.running) activeWinProc.running = false;
    }
}
