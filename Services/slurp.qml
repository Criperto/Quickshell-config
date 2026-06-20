import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import quickshell 1.0

ShellRoot {
    id: root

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
                        console.log("SELECTION:" + x + "," + y + " " + w + "x" + h);
                    }
                } catch(e) {
                    console.log("CANCEL");
                }
                Qt.callLater(Qt.quit);
            }
        }
    }

    // Método global para finalizar la selección
    function handleSelectionFinished(absX, absY, w, h) {
        if (w < 5 && h < 5) {
            // Clic puntual: intentar capturar la ventana activa
            activeWinProc.running = true;
        } else {
            // Arrastre completo: retornar las coordenadas calculadas
            console.log("SELECTION:" + Math.round(absX) + "," + Math.round(absY) + " " + Math.round(w) + "x" + Math.round(h));
            Qt.callLater(Qt.quit);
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
                        if (hasContent) {
                            fadeInAnim.start();
                        }
                    }
                }

                // Temporizador para diferir la captura de frame y evitar advertencias del compositor
                Timer {
                    id: delayCaptureTimer
                    interval: 100
                    running: true
                    repeat: false
                    onTriggered: screenshotBuffer.captureFrame()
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

                // Capa de atenuación de pantalla con recorte (Hole Cutout) para que el interior brille
                Item {
                    id: overlayContainer
                    anchors.fill: parent
                    opacity: 0.0

                    // ⚠️ REGLA DE RENDIMIENTO QML: Animar opacity con NumberAnimation estándar
                    NumberAnimation on opacity {
                        id: fadeInAnim
                        from: 0.0
                        to: parseFloat(Quickshell.env("SLURP_BG_OPACITY") || "0.6")
                        duration: 150
                        running: false
                    }

                    // Fondo atenuado: 4 rectángulos que dejan libre el interior del recorte
                    readonly property color dimColor: Quickshell.env("SLURP_BG_COLOR") || Theme.surface

                    // Rectangle superior
                    Rectangle {
                        color: overlayContainer.dimColor
                        x: 0; y: 0
                        width: parent.width
                        height: win.drawing ? win.rectY : parent.height
                    }

                    // Rectangle inferior
                    Rectangle {
                        color: overlayContainer.dimColor
                        x: 0; y: win.drawing ? (win.rectY + win.rectH) : 0
                        width: parent.width
                        height: win.drawing ? (parent.height - (win.rectY + win.rectH)) : 0
                    }

                    // Rectangle izquierdo
                    Rectangle {
                        color: overlayContainer.dimColor
                        x: 0; y: win.rectY
                        width: win.drawing ? win.rectX : 0
                        height: win.drawing ? win.rectH : 0
                    }

                    // Rectangle derecho
                    Rectangle {
                        color: overlayContainer.dimColor
                        x: win.drawing ? (win.rectX + win.rectW) : 0
                        y: win.rectY
                        width: win.drawing ? (parent.width - (win.rectX + win.rectW)) : 0
                        height: win.drawing ? win.rectH : 0
                    }
                }

                MouseArea {
                    id: mouseArea
                    anchors.fill: parent
                    hoverEnabled: true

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
                            win.drawing = false;
                            root.handleSelectionFinished(
                                modelData.x + win.rectX,
                                modelData.y + win.rectY,
                                win.rectW,
                                win.rectH
                            );
                        }
                    }
                }

                // ── UI del Rectángulo de Selección ────────────────────────────────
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

                    // Borde Superior
                    Item {
                        width: parent.width
                        height: parent.pillThickness
                        anchors.top: parent.top
                        clip: true
                        Repeater {
                            model: Math.floor(parent.width / (selectionRect.pillLen + selectionRect.pillSpacing))
                            Rectangle {
                                width: selectionRect.pillLen
                                height: parent.height
                                radius: height / 2
                                color: selectionRect.borderColor
                                x: index * (selectionRect.pillLen + selectionRect.pillSpacing)
                                
                                // Animación de aparición
                                scale: 0
                                Component.onCompleted: scale = 1
                                Behavior on scale { NumberAnimation { duration: 150 } }
                            }
                        }
                    }

                    // Borde Inferior
                    Item {
                        width: parent.width
                        height: parent.pillThickness
                        anchors.bottom: parent.bottom
                        clip: true
                        Repeater {
                            model: Math.floor(parent.width / (selectionRect.pillLen + selectionRect.pillSpacing))
                            Rectangle {
                                width: selectionRect.pillLen
                                height: parent.height
                                radius: height / 2
                                color: selectionRect.borderColor
                                x: index * (selectionRect.pillLen + selectionRect.pillSpacing)

                                scale: 0
                                Component.onCompleted: scale = 1
                                Behavior on scale { NumberAnimation { duration: 150 } }
                            }
                        }
                    }

                    // Borde Izquierdo
                    Item {
                        width: parent.pillThickness
                        height: parent.height
                        anchors.left: parent.left
                        clip: true
                        Repeater {
                            model: Math.floor(parent.height / (selectionRect.pillLen + selectionRect.pillSpacing))
                            Rectangle {
                                width: parent.width
                                height: selectionRect.pillLen
                                radius: width / 2
                                color: selectionRect.borderColor
                                y: index * (selectionRect.pillLen + selectionRect.pillSpacing)

                                scale: 0
                                Component.onCompleted: scale = 1
                                Behavior on scale { NumberAnimation { duration: 150 } }
                            }
                        }
                    }

                    // Borde Derecho
                    Item {
                        width: parent.pillThickness
                        height: parent.height
                        anchors.right: parent.right
                        clip: true
                        Repeater {
                            model: Math.floor(parent.height / (selectionRect.pillLen + selectionRect.pillSpacing))
                            Rectangle {
                                width: parent.width
                                height: selectionRect.pillLen
                                radius: width / 2
                                color: selectionRect.borderColor
                                y: index * (selectionRect.pillLen + selectionRect.pillSpacing)

                                scale: 0
                                Component.onCompleted: scale = 1
                                Behavior on scale { NumberAnimation { duration: 150 } }
                            }
                        }
                    }

                    // ── Corchetes de Esquina (Clipped Rounded Rectangles para radio de 12 exacto) ──
                    readonly property real bracketSize: 24
                    readonly property real bracketThick: 4 // Grosor unificado a 4px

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

                // ── Burbuja de Resolución con Fondo de Theme.background ─────────
                Rectangle {
                    id: resolutionBubble
                    visible: win.drawing
                    
                    width: resText.width + 20
                    height: resText.height + 10
                    radius: 8

                    color: Qt.rgba(Theme.background.r, Theme.background.g, Theme.background.b, 0.9)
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

                // ── Lupa (Magnifier) Circular sin Bordes ───────────────────────────
                Rectangle {
                    id: magnifier
                    width: 120
                    height: 120
                    radius: width / 2
                    visible: win.drawing && (Quickshell.env("SLURP_SHOW_MAGNIFIER") !== "false")

                    color: "transparent"
                    border.width: 0 // Sin bordes
                    layer.enabled: true // Recorte circular perfecto de la textura interna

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
