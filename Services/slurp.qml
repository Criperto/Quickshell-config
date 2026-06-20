import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import quickshell 1.0

ShellRoot {
    id: root

    property var activeWinTriggerWindow: null

    // Proceso asíncrono para capturar la ventana activa de Hyprland si es un clic simple (Puntual)
    Process {
        id: activeWinProc
        command: ["hyprctl", "activewindow", "-j"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var data = JSON.parse(text);
                    if (data && data.at && data.size) {
                        var x = data.at[0];
                        var y = data.at[1];
                        var w = data.size[0];
                        var h = data.size[1];
                        
                        var outputFile = Quickshell.env("SLURP_OUTPUT_FILE");
                        if (outputFile && root.activeWinTriggerWindow) {
                            var tw = root.activeWinTriggerWindow;
                            tw.forceCutout(x, y, w, h);
                            tw.grabCutout(outputFile, x, y, w, h);
                            return; // Esperar a que el grabTimer guarde y llame a Qt.quit
                        } else {
                            console.log("SELECTION:" + x + "," + y + " " + w + "x" + h);
                        }
                    }
                } catch(e) {
                    console.log("CANCEL");
                }
                Qt.callLater(Qt.quit);
            }
        }
    }

    // Método global para finalizar la selección
    function handleSelectionFinished(absX, absY, w, h, targetWindow) {
        var outputFile = Quickshell.env("SLURP_OUTPUT_FILE");
        if (outputFile && w >= 5 && h >= 5) {
            // Si hay un archivo de salida solicitado, capturamos el cropSourceItem (original sin atenuar)
            targetWindow.cropSourceItem.grabToImage(function(result) {
                if (result.saveToFile(outputFile)) {
                    console.log("SELECTION:" + Math.round(absX) + "," + Math.round(absY) + " " + Math.round(w) + "x" + Math.round(h));
                } else {
                    console.log("ERROR: Failed to save grab to " + outputFile);
                }
                Qt.callLater(Qt.quit);
            });
        } else {
            if (w < 5 && h < 5) {
                // Clic puntual: intentar capturar la ventana activa
                root.activeWinTriggerWindow = targetWindow;
                activeWinProc.running = true;
            } else {
                // Arrastre completo: retornar las coordenadas calculadas
                console.log("SELECTION:" + Math.round(absX) + "," + Math.round(absY) + " " + Math.round(w) + "x" + Math.round(h));
                Qt.callLater(Qt.quit);
            }
        }
    }

    // Variantes para instanciar una ventana por cada monitor físico
    Variants {
        model: Quickshell.screens
        Scope {
            id: screenScope
            required property ShellScreen modelData

            PanelWindow {
                id: win
                screen: modelData
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
                WlrLayershell.namespace: "qs-slurp"
                exclusionMode: ExclusionMode.Ignore // Ignorar zonas exclusivas para cubrir la pantalla completa
                anchors { top: true; bottom: true; left: true; right: true }
                color: "transparent"

                // Elemento contenedor para capturar atajos de teclado de forma segura
                Item {
                    id: keyGrabber
                    focus: true
                    anchors.fill: parent
                    Component.onCompleted: forceActiveFocus()

                    Keys.onPressed: (event) => {
                        if (event.key === Qt.Key_Escape || event.key === Qt.Key_Q) {
                            Qt.callLater(Qt.quit);
                        }
                    }
                }

                // Captura estática del escritorio al inicializar
                ScreencopyView {
                    id: screenshotBuffer
                    captureSource: modelData
                    live: false
                    paintCursor: false
                    anchors.fill: parent

                    onHasContentChanged: {
                        win.checkAndStartFadeIn();
                    }
                }

                // Temporizador para diferir la captura de frame y evitar advertencias del compositor
                Timer {
                    id: delayCaptureTimer
                    interval: 100
                    running: true
                    repeat: false
                    onTriggered: {
                        screenshotBuffer.captureFrame();
                        brightScreenshot.captureFrame();
                    }
                }

                // Capa de atenuación de pantalla (dimming overlay)
                Rectangle {
                    id: overlayBg
                    anchors.fill: parent
                    color: Quickshell.env("SLURP_BG_COLOR") || Theme.surface
                    opacity: 0.0

                    // ⚠️ REGLA DE RENDIMIENTO QML: Animar opacity con NumberAnimation estándar
                    NumberAnimation on opacity {
                        id: fadeInAnim
                        from: 0.0
                        to: parseFloat(Quickshell.env("SLURP_BG_OPACITY") || "0.6")
                        duration: 150
                        running: false
                    }
                }

                // Lógica de arrastre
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
                readonly property real currentRadius: isSmall ? 6 : 12

                readonly property alias selectionCutoutItem: selectionCutout
                readonly property alias cropSourceItem: cropSource
                property bool forceCutoutVisible: false

                function forceCutout(absX, absY, w, h) {
                    var localX = absX - modelData.x;
                    var localY = absY - modelData.y;
                    
                    startX = localX;
                    startY = localY;
                    curX = localX + w;
                    curY = localY + h;
                    forceCutoutVisible = true;
                    drawing = true;
                }

                function grabCutout(outputFile, absX, absY, w, h) {
                    grabTimer.outputFile = outputFile;
                    grabTimer.absX = absX;
                    grabTimer.absY = absY;
                    grabTimer.w = w;
                    grabTimer.h = h;
                    grabTimer.start();
                }

                function checkAndStartFadeIn() {
                    if (screenshotBuffer.hasContent && brightScreenshot.hasContent) {
                        fadeInAnim.start();
                    }
                }

                Timer {
                    id: grabTimer
                    interval: 50
                    repeat: false
                    property string outputFile: ""
                    property real absX: 0
                    property real absY: 0
                    property real w: 0
                    property real h: 0
                    onTriggered: {
                        cropSource.grabToImage(function(result) {
                            if (result.saveToFile(outputFile)) {
                                console.log("SELECTION:" + Math.round(absX) + "," + Math.round(absY) + " " + Math.round(w) + "x" + Math.round(h));
                            } else {
                                console.log("ERROR: Failed to save grab to " + outputFile);
                            }
                            Qt.callLater(Qt.quit);
                        });
                    }
                }

                ShaderEffectSource {
                    id: cropSource
                    sourceItem: screenshotBuffer
                    sourceRect: Qt.rect(win.rectX, win.rectY, win.rectW, win.rectH)
                    width: win.rectW
                    height: win.rectH
                    visible: false
                }

                // ── Recorte de Selección (Cutout) con esquinas redondeadas de 12px ──
                ClippingRectangle {
                    id: selectionCutout
                    x: win.rectX
                    y: win.rectY
                    width: win.rectW
                    height: win.rectH
                    visible: win.drawing || win.forceCutoutVisible
                    radius: win.currentRadius
                    clip: true
                    color: "transparent"
                    border.width: 0

                    ScreencopyView {
                        id: brightScreenshot
                        captureSource: modelData
                        live: false
                        paintCursor: false
                        x: -selectionCutout.x
                        y: -selectionCutout.y
                        width: win.width
                        height: win.height

                        onHasContentChanged: {
                            win.checkAndStartFadeIn();
                        }
                    }
                }

                MouseArea {
                    id: mouseArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.CrossCursor

                    onPressed: (mouse) => {
                        win.drawing = true;
                        win.startX = mouse.x;
                        win.startY = mouse.y;
                        win.curX = mouse.x;
                        win.curY = mouse.y;
                    }

                    onPositionChanged: (mouse) => {
                        if (win.drawing) {
                            win.curX = Math.max(0, Math.min(mouse.x, win.width));
                            win.curY = Math.max(0, Math.min(mouse.y, win.height));
                        }
                    }

                    onReleased: (mouse) => {
                        if (win.drawing) {
                            var outputFile = Quickshell.env("SLURP_OUTPUT_FILE");
                            if (!outputFile) {
                                win.drawing = false;
                            }
                            root.handleSelectionFinished(
                                modelData.x + win.rectX,
                                modelData.y + win.rectY,
                                win.rectW,
                                win.rectH,
                                win
                            );
                        }
                    }
                }

                // ── UI del Rectángulo de Selección (Bordes y Esquinas sin recortar) ──
                Item {
                    id: selectionRect
                    x: win.rectX
                    y: win.rectY
                    width: win.rectW
                    height: win.rectH
                    visible: win.drawing

                    // Parámetros estéticos unificados
                    readonly property real pillLen: 12
                    readonly property real pillSpacing: 8
                    readonly property real pillThickness: 4 // Grosor unificado a 4px para coincidir con las esquinas
                    readonly property color borderColor: Quickshell.env("SLURP_BORDER_COLOR") || Theme.accent
                    readonly property real bracketSize: 24
                    readonly property real bracketThick: 4

                    // Cuadrado unificado cuando el tamaño es <= 47
                    Rectangle {
                        id: unifiedSquare
                        anchors.fill: parent
                        color: "transparent"
                        border.color: selectionRect.borderColor
                        border.width: selectionRect.pillThickness
                        radius: win.currentRadius
                        visible: win.isSmall
                    }

                    // Contenedor para la UI detallada (esquinas y líneas discontinuas)
                    Item {
                        id: detailedUI
                        anchors.fill: parent
                        visible: !win.isSmall

                        // Borde Superior (con márgenes de 24px para no pisar las esquinas)
                    Item {
                        height: selectionRect.pillThickness
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.leftMargin: 24
                        anchors.right: parent.right
                        anchors.rightMargin: 24
                        clip: true
                        Repeater {
                            model: 200 // Modelo fijo para evitar la recreación de items y el molesto parpadeo
                            Rectangle {
                                readonly property real pillPos: index * (selectionRect.pillLen + selectionRect.pillSpacing)
                                readonly property bool active: (pillPos + selectionRect.pillLen) <= parent.width

                                width: selectionRect.pillLen
                                height: parent.height
                                radius: height / 2
                                color: selectionRect.borderColor
                                x: pillPos
                                
                                // Animación suave individual al activarse/desactivarse
                                scale: active ? 1 : 0
                                Behavior on scale { NumberAnimation { duration: 150 } }
                            }
                        }
                    }

                    // Borde Inferior (con márgenes de 24px)
                    Item {
                        height: selectionRect.pillThickness
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.leftMargin: 24
                        anchors.right: parent.right
                        anchors.rightMargin: 24
                        clip: true
                        Repeater {
                            model: 200
                            Rectangle {
                                readonly property real pillPos: index * (selectionRect.pillLen + selectionRect.pillSpacing)
                                readonly property bool active: (pillPos + selectionRect.pillLen) <= parent.width

                                width: selectionRect.pillLen
                                height: parent.height
                                radius: height / 2
                                color: selectionRect.borderColor
                                x: pillPos

                                scale: active ? 1 : 0
                                Behavior on scale { NumberAnimation { duration: 150 } }
                            }
                        }
                    }

                    // Borde Izquierdo (con márgenes de 24px)
                    Item {
                        width: selectionRect.pillThickness
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.topMargin: 24
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 24
                        clip: true
                        Repeater {
                            model: 150
                            Rectangle {
                                readonly property real pillPos: index * (selectionRect.pillLen + selectionRect.pillSpacing)
                                readonly property bool active: (pillPos + selectionRect.pillLen) <= parent.height

                                width: parent.width
                                height: selectionRect.pillLen
                                radius: width / 2
                                color: selectionRect.borderColor
                                y: pillPos

                                scale: active ? 1 : 0
                                Behavior on scale { NumberAnimation { duration: 150 } }
                            }
                        }
                    }

                    // Borde Derecho (con márgenes de 24px)
                    Item {
                        width: selectionRect.pillThickness
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.topMargin: 24
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 24
                        clip: true
                        Repeater {
                            model: 150
                            Rectangle {
                                readonly property real pillPos: index * (selectionRect.pillLen + selectionRect.pillSpacing)
                                readonly property bool active: (pillPos + selectionRect.pillLen) <= parent.height

                                width: parent.width
                                height: selectionRect.pillLen
                                radius: width / 2
                                color: selectionRect.borderColor
                                y: pillPos

                                scale: active ? 1 : 0
                                Behavior on scale { NumberAnimation { duration: 150 } }
                            }
                        }
                    }

                    // ── Corchetes de Esquina (Clipped Rounded Rectangles para radio de 12 exacto) ──

                    // Top Left
                    Item {
                        width: selectionRect.bracketSize; height: selectionRect.bracketSize
                        anchors.top: parent.top; anchors.left: parent.left
                        clip: true
                        Rectangle {
                            width: 48; height: 48
                            radius: 12
                            color: "transparent"
                            border.color: selectionRect.borderColor
                            border.width: selectionRect.bracketThick
                            anchors.top: parent.top; anchors.left: parent.left
                        }
                    }

                    // Top Right
                    Item {
                        width: selectionRect.bracketSize; height: selectionRect.bracketSize
                        anchors.top: parent.top; anchors.right: parent.right
                        clip: true
                        Rectangle {
                            width: 48; height: 48
                            radius: 12
                            color: "transparent"
                            border.color: selectionRect.borderColor
                            border.width: selectionRect.bracketThick
                            anchors.top: parent.top; anchors.right: parent.right
                        }
                    }

                    // Bottom Left
                    Item {
                        width: selectionRect.bracketSize; height: selectionRect.bracketSize
                        anchors.bottom: parent.bottom; anchors.left: parent.left
                        clip: true
                        Rectangle {
                            width: 48; height: 48
                            radius: 12
                            color: "transparent"
                            border.color: selectionRect.borderColor
                            border.width: selectionRect.bracketThick
                            anchors.bottom: parent.bottom; anchors.left: parent.left
                        }
                    }

                    // Bottom Right
                    Item {
                        width: selectionRect.bracketSize; height: selectionRect.bracketSize
                        anchors.bottom: parent.bottom; anchors.right: parent.right
                        clip: true
                        Rectangle {
                            width: 48; height: 48
                            radius: 12
                            color: "transparent"
                            border.color: selectionRect.borderColor
                            border.width: selectionRect.bracketThick
                            anchors.bottom: parent.bottom; anchors.right: parent.right
                        }
                    }
                    }
                }

                // ── Burbuja de Resolución con Fondo de Theme.color0 ─────────────
                Rectangle {
                    id: resolutionBubble
                    visible: win.drawing
                    
                    width: resText.width + 20
                    height: resText.height + 10
                    radius: 8

                    color: Qt.rgba(Theme.color0.r, Theme.color0.g, Theme.color0.b, 0.9) // Corregido: Usar Theme.color0
                    border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.15)
                    border.width: 1

                    // Posicionamiento inteligente con colisión
                    readonly property real preferredX: win.rectX + (win.rectW - width) / 2
                    readonly property real preferredY: win.rectY + win.rectH + 10

                    x: Math.max(10, Math.min(preferredX, win.width - width - 10))
                    y: {
                        if (preferredY + height + 10 > win.height) {
                            if (win.rectY - height - 10 >= 10) {
                                return win.rectY - height - 10;
                            }
                            return win.rectY + win.rectH - height - 10;
                        }
                        return preferredY;
                    }

                    Text {
                        id: resText
                        anchors.centerIn: parent
                        text: Math.round(win.rectW) + " x " + Math.round(win.rectH)
                        font.family: Theme.fontFamily
                        font.pointSize: 11
                        font.bold: true
                        color: Theme.text
                    }
                }

                // ── Lupa (Magnifier) Circular sin Bordes usando ClippingRectangle ──
                ClippingRectangle {
                    id: magnifier
                    width: 120
                    height: 120
                    radius: width / 2 // Circular
                    clip: true // Recorte circular perfecto
                    visible: win.drawing && (Quickshell.env("SLURP_SHOW_MAGNIFIER") !== "false")

                    color: "transparent"
                    border.width: 0 // Sin bordes

                    // Posicionar la lupa compensando los límites de pantalla
                    readonly property real posX: mouseArea.mouseX + 25
                    readonly property real posY: mouseArea.mouseY - height - 25

                    x: (posX + width + 10 > win.width) ? mouseArea.mouseX - width - 25 : Math.max(10, posX)
                    y: (posY < 10) ? mouseArea.mouseY + 25 : posY

                    // Captura ampliada de la textura de la pantalla
                    ShaderEffectSource {
                        id: zoomSource
                        anchors.fill: parent
                        sourceItem: screenshotBuffer
                        sourceRect: Qt.rect(mouseArea.mouseX - 15, mouseArea.mouseY - 15, 30, 30)
                    }

                    // Retícula de mira central (Crosshair)
                    Rectangle {
                        width: parent.width; height: 1
                        color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.6)
                        anchors.centerIn: parent
                    }
                    Rectangle {
                        width: 1; height: parent.height
                        color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.6)
                        anchors.centerIn: parent
                    }
                }
            }
        }
    }
}
