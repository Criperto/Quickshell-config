import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import CripertoShell 1.0
import ".."
import "../widgets"

PanelWindow {
    id: win
    visible: true
    screen: (Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0] : null
    implicitWidth: 1000
    implicitHeight: 800
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "qs-gradient-test-harness"

    Item {
        id: testRoot
        width: 1000
        height: 800
        property bool c16Active: false
        Timer { interval: 90; running: true; repeat: false; onTriggered: testRoot.c16Active = true }

            // ── Celda 1 (0,0): Lineal 3 stops Red(0) -> Green(0.5) -> Blue(1) ──
            LockGradientFill {
                x: 0; y: 0; width: 200; height: 200
                gradientData: ({
                    enabled: true,
                    type: "linear",
                    p0x: 0.5, p0y: 0.0,
                    p1x: 0.5, p1y: 1.0,
                    p2x: 1.0, p2y: 0.0,
                    stops: [
                        { pos: 0.0, isCustom: true, hex: "#ff0000", alpha: 1.0 },
                        { pos: 0.5, isCustom: true, hex: "#00ff00", alpha: 1.0 },
                        { pos: 1.0, isCustom: true, hex: "#0000ff", alpha: 1.0 }
                    ]
                })
            }

            // ── Celda 2 (200,0): Radial Red(center) -> Blue(edge) ──
            LockGradientFill {
                x: 200; y: 0; width: 200; height: 200
                gradientData: ({
                    enabled: true,
                    type: "radial",
                    p0x: 0.5, p0y: 0.5,
                    p1x: 0.95, p1y: 0.5,
                    p2x: 0.5, p2y: 0.95,
                    stops: [
                        { pos: 0.0, isCustom: true, hex: "#ff0000", alpha: 1.0 },
                        { pos: 1.0, isCustom: true, hex: "#0000ff", alpha: 1.0 }
                    ]
                })
            }

            // ── Celda 3 (400,0): Diamante White(center) -> Black(edge) ──
            LockGradientFill {
                x: 400; y: 0; width: 200; height: 200
                gradientData: ({
                    enabled: true,
                    type: "diamond",
                    p0x: 0.5, p0y: 0.5,
                    p1x: 0.9, p1y: 0.5,
                    p2x: 0.5, p2y: 0.9,
                    stops: [
                        { pos: 0.0, isCustom: true, hex: "#ffffff", alpha: 1.0 },
                        { pos: 1.0, isCustom: true, hex: "#000000", alpha: 1.0 }
                    ]
                })
            }

            // ── Celda 4 (0,200): Bloque blanco recortado por Máscara con Degradado de Opacidad 100% -> 0% ──
            Item {
                x: 0; y: 200; width: 200; height: 200

                Item {
                    id: c4Mask
                    anchors.fill: parent
                    visible: false
                    layer.enabled: true
                    LockGradientFill {
                        anchors.fill: parent
                        gradientData: ({
                            enabled: true,
                            type: "linear",
                            p0x: 0.5, p0y: 0.0,
                            p1x: 0.5, p1y: 1.0,
                            p2x: 1.0, p2y: 0.0,
                            stops: [
                                { pos: 0.0, isCustom: true, hex: "#ffffff", alpha: 1.0 },
                                { pos: 1.0, isCustom: true, hex: "#ffffff", alpha: 0.0 }
                            ]
                        })
                    }
                }

                Item {
                    anchors.fill: parent
                    layer.enabled: true
                    layer.effect: LockAlphaMaskEffect {
                        maskSource: c4Mask
                        inverted: 0.0
                    }
                    Rectangle {
                        anchors.fill: parent
                        color: "#ff8800"
                    }
                }
            }

            // ── Celda 5 (200,200): maskFeather=40 expandiendo mitad izquierda hacia la derecha ──
            Item {
                x: 200; y: 200; width: 200; height: 200

                Item {
                    id: c5RawMask
                    anchors.fill: parent
                    visible: false
                    Rectangle {
                        x: 0; y: 0; width: 100; height: 200
                        color: "#ffffff"
                    }
                }

                LockMaskFeatherEffect {
                    anchors.fill: parent
                    maskItem: c5RawMask
                    featherPx: 40.0
                    mode: 0.0
                    live: true
                }
            }

            // ── Celda 6 (400,200): Borde con strokeGradient Cyan->Magenta y Relleno Amarillo ──
            Item {
                x: 400; y: 200; width: 200; height: 200

                Rectangle {
                    x: 20; y: 20; width: 160; height: 160
                    color: "#ffff00"
                }

                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    layer.enabled: true
                    layer.effect: LockGradientEffect {
                        useSourceAlpha: 1.0
                        gradientData: ({
                            enabled: true,
                            type: "linear",
                            p0x: 0.0, p0y: 0.5,
                            p1x: 1.0, p1y: 0.5,
                            p2x: 0.0, p2y: 1.0,
                            stops: [
                                { pos: 0.0, isCustom: true, hex: "#00ffff", alpha: 1.0 },
                                { pos: 1.0, isCustom: true, hex: "#ff00ff", alpha: 1.0 }
                            ]
                        })
                    }
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: "#ffffff"
                        strokeWidth: 20
                        PathRectangle { x: 15; y: 15; width: 170; height: 170 }
                    }
                }
            }

            // ── Celda 7 (600,0): Angular (0.0=Rojo, 0.25=Verde, 0.5=Azul, 0.75=Amarillo) ──
            LockGradientFill {
                x: 600; y: 0; width: 200; height: 200
                gradientData: ({
                    enabled: true,
                    type: "angular",
                    p0x: 0.5, p0y: 0.5,
                    p1x: 1.0, p1y: 0.5,
                    p2x: 0.5, p2y: 1.0,
                    stops: [
                        { pos: 0.0,  isCustom: true, hex: "#ff0000", alpha: 1.0 },
                        { pos: 0.25, isCustom: true, hex: "#00ff00", alpha: 1.0 },
                        { pos: 0.5,  isCustom: true, hex: "#0000ff", alpha: 1.0 },
                        { pos: 0.75, isCustom: true, hex: "#ffff00", alpha: 1.0 }
                    ]
                })
            }

            // ── Celda 8 (600,200): LockLiquidGlass con tintGradient (binding 3) ──
            Item {
                x: 600; y: 200; width: 200; height: 200

                Rectangle {
                    id: mockWallBg
                    anchors.fill: parent
                    color: "#222222"
                }

                LockLiquidGlass {
                    anchors.fill: parent
                    shapeMode: 0.0
                    wallpaperItem: mockWallBg
                    screenSize: Qt.size(800, 400)
                    centerPos: Qt.point(700, 300)
                    tintAmount: 0.9
                    frost: 0.5
                    bezel: 12
                    thickness: 8
                    tintGradient: ({
                        enabled: true,
                        type: "linear",
                        p0x: 0.0, p0y: 0.5,
                        p1x: 1.0, p1y: 0.5,
                        p2x: 0.0, p2y: 1.0,
                        stops: [
                            { pos: 0.0, isCustom: true, hex: "#ff0000", alpha: 1.0 },
                            { pos: 1.0, isCustom: true, hex: "#0000ff", alpha: 1.0 }
                        ]
                    })
                }
            }

            // ── Celda 9 (0,400): Smart Per-Char Split ("3" detrás del verde, "4" al frente) ──
            Item {
                x: 0; y: 400; width: 400; height: 200
                clip: true

                property var splitData: ({
                    chars: [
                        { ch: "3", sx: 0, sy: 0, sw: 200, sh: 200, occ: 0.25, overLimit: false },
                        { ch: "4", sx: 200, sy: 0, sw: 200, sh: 200, occ: 0.75, overLimit: true }
                    ],
                    anyOver: true,
                    allOver: false,
                    mixed: true,
                    maxOcclusion: 0.75
                })

                // Pass A (z=1): bloque rojo izquierdo ("3") y bloque rojo derecho ("4", filtrado)
                Item {
                    id: c9PassA
                    anchors.fill: parent
                    z: 1
                    Item {
                        id: c9UnderMask
                        anchors.fill: parent
                        visible: false
                        layer.enabled: true
                        Rectangle { x: 0; y: 0; width: 200; height: 200; color: "#ffffff" }
                    }
                    Item {
                        anchors.fill: parent
                        layer.enabled: true
                        layer.effect: LockAlphaMaskEffect { maskSource: c9UnderMask; inverted: 0.0 }
                        Rectangle { x: 40; y: 40; width: 120; height: 120; color: "#ff0000" }
                        Rectangle { x: 240; y: 40; width: 120; height: 120; color: "#ff0000" }
                    }
                }

                // Sujeto simulado en z=2 (cubre parte de ambos cuadros)
                Rectangle {
                    z: 2
                    x: 80; y: 60; width: 240; height: 80
                    color: "#00ff00"
                }

                // Pass B (z=100): caracter "4" sobre límite salta al frente encima del verde
                Item {
                    id: c9PassB
                    anchors.fill: parent
                    z: 100
                    Item {
                        id: c9OverMask
                        anchors.fill: parent
                        visible: false
                        layer.enabled: true
                        Rectangle { x: 200; y: 0; width: 200; height: 200; color: "#ffffff" }
                    }
                    Item {
                        anchors.fill: parent
                        layer.enabled: true
                        layer.effect: LockAlphaMaskEffect { maskSource: c9OverMask; inverted: 0.0 }
                        Rectangle { x: 40; y: 40; width: 120; height: 120; color: "#ff0000" }
                        Rectangle { x: 240; y: 40; width: 120; height: 120; color: "#ff0000" }
                    }
                }
            }


            // ── Celda 10 (0,600): stops vía Repeater (QVariantList) ──
            Item {
                x: 400; y: 400; width: 200; height: 100
                Repeater {
                    model: [({ g: { enabled: true, type: "linear", p0x: 0.0, p0y: 0.5, p1x: 1.0, p1y: 0.5, p2x: 0.0, p2y: 1.0,
                        stops: [ { pos: 0.0, colorChoice: "accent", isCustom: true, hex: "#ef4444", alpha: 1.0 },
                                 { pos: 1.0, colorChoice: "accent", isCustom: true, hex: "#22c55e", alpha: 1.0 } ] } })]
                    delegate: LockGradientFill {
                        required property var modelData
                        anchors.fill: parent
                        gradientData: modelData.g
                    }
                }
            }

            // ── Celda 11: stencil con degradado alpha dentro de contenedor visible:false ──
            Item {
                x: 600; y: 400; width: 200; height: 200
                Item {
                    id: c11Stencil
                    anchors.fill: parent
                    visible: false
                    layer.enabled: true
                    Item { id: c11Raw; anchors.fill: parent; visible: false
                        Rectangle { anchors.fill: parent; color: "#ffffff" } }
                    ShaderEffectSource { id: c11Tex; anchors.fill: parent; visible: false; live: true; sourceItem: c11Raw }
                    LockGradientEffect {
                        anchors.fill: parent
                        source: c11Tex
                        gradientData: ({ enabled: true, type: "linear", p0x: 0.5, p0y: 0.0, p1x: 0.5, p1y: 1.0, p2x: 1.0, p2y: 0.0,
                            stops: [ { pos: 0.0, isCustom: true, hex: "#ffffff", alpha: 1.0 }, { pos: 1.0, isCustom: true, hex: "#ffffff", alpha: 0.0 } ] })
                    }
                }
                Item {
                    anchors.fill: parent
                    layer.enabled: true
                    layer.effect: LockAlphaMaskEffect { maskSource: c11Stencil; inverted: 0.0 }
                    Rectangle { anchors.fill: parent; color: "#ff8800" }
                }
            }

            // ── Celda 12: Regresión lqMaskWrap + ShaderEffectSource(hideSource) con toggle false -> true ──
            Item {
                id: c12Cell
                x: 0; y: 600; width: 200; height: 200
                property bool c12Active: false

                Timer {
                    interval: 120
                    running: true
                    repeat: false
                    onTriggered: c12Cell.c12Active = true
                }

                Item {
                    id: c12Stencil
                    anchors.fill: parent
                    visible: false
                    layer.enabled: c12Cell.c12Active
                    Rectangle { x: 100; y: 0; width: 100; height: 200; color: "#ffffff" }
                }

                Component {
                    id: c12MaskComp
                    LockAlphaMaskEffect { maskSource: c12Stencil; inverted: 1.0 }
                }

                Item {
                    id: c12MaskWrap
                    anchors.fill: parent
                    Item {
                        anchors.fill: parent
                        layer.enabled: c12Cell.c12Active
                        layer.effect: c12Cell.c12Active ? c12MaskComp : null
                        Rectangle { anchors.fill: parent; color: "#ffffff" }
                    }
                }

                ShaderEffectSource {
                    id: c12LiquidMask
                    anchors.fill: parent
                    visible: false
                    hideSource: true
                    live: true
                    sourceItem: c12MaskWrap
                }

                Item {
                    anchors.fill: parent
                    layer.enabled: true
                    layer.effect: LockAlphaMaskEffect { maskSource: c12LiquidMask; inverted: 0.0 }
                    Rectangle { anchors.fill: parent; color: "#00d4ff" }
                }
            }

            // ── Celda 13: Regresión texto sólido normal con charPass toggle false -> true ──
            Item {
                id: c13Cell
                x: 200; y: 600; width: 200; height: 200
                property bool c13Active: false

                Timer {
                    interval: 120
                    running: true
                    repeat: false
                    onTriggered: c13Cell.c13Active = true
                }

                Item {
                    id: c13Stencil
                    anchors.fill: parent
                    visible: false
                    layer.enabled: c13Cell.c13Active
                    Rectangle { x: 100; y: 0; width: 100; height: 200; color: "#ffffff" }
                }

                Component {
                    id: c13MaskComp
                    LockAlphaMaskEffect { maskSource: c13Stencil; inverted: 1.0 }
                }

                Item {
                    id: c13TextCharMaskWrap
                    anchors.fill: parent
                    layer.enabled: c13Cell.c13Active
                    layer.effect: c13Cell.c13Active ? c13MaskComp : null
                    Text {
                        anchors.centerIn: parent
                        text: "MM"
                        color: "#ffffff"
                        renderType: Text.CurveRendering
                        font.pixelSize: 110
                        font.weight: 900
                    }
                }
            }

            // ── Celda 14: Círculo EditableShape con strokeGradient 6px sin corte FBO en los 4 polos ──
            Item {
                x: 425; y: 625; width: 150; height: 150
                EditableShape {
                    anchors.fill: parent
                    screenWidth: 150; screenHeight: 150; isEditMode: false
                    shapeData: ({
                        id: "c14_circle_stroke", type: "shape", shapeType: "circle",
                        posX_ratio: 0.5, posY_ratio: 0.5, baseWidth: 150, baseHeight: 150,
                        fillAlpha: 0.0, strokeEnabled: true, strokeWidth: 6.0,
                        strokeGradient: {
                            enabled: true, type: "linear", p0x: 0.0, p0y: 0.0, p1x: 1.0, p1y: 1.0, p2x: 0.0, p2y: 1.0,
                            stops: [ { pos: 0.0, isCustom: true, hex: "#ffffff", alpha: 1.0 }, { pos: 1.0, isCustom: true, hex: "#00ffcc", alpha: 1.0 } ]
                        }
                    })
                }
            }

            // ── Celda 15: Variantes de reloj divididas en 4 dígitos (hh[0], hh[1], mm[0], mm[1]) ──
            Item {
                x: 600; y: 600; width: 200; height: 200
                Item {
                    x: 0; y: 0; width: 100; height: 100
                    EditableClock {
                        anchors.fill: parent
                        screenWidth: 100; screenHeight: 100; isEditMode: false
                        clockData: ({ id: "c15_h1", type: "clock", timeFormat: 7, posX_ratio: 0.5, posY_ratio: 0.5, baseFontSize: 56, textColorChoice: "custom", textCustomHex: "#ff5577" })
                    }
                }
                Item {
                    x: 100; y: 0; width: 100; height: 100
                    EditableClock {
                        anchors.fill: parent
                        screenWidth: 100; screenHeight: 100; isEditMode: false
                        clockData: ({ id: "c15_h2", type: "clock", timeFormat: 8, posX_ratio: 0.5, posY_ratio: 0.5, baseFontSize: 56, textColorChoice: "custom", textCustomHex: "#55ff77" })
                    }
                }
                Item {
                    x: 0; y: 100; width: 100; height: 100
                    EditableClock {
                        anchors.fill: parent
                        screenWidth: 100; screenHeight: 100; isEditMode: false
                        clockData: ({ id: "c15_m1", type: "clock", timeFormat: 9, posX_ratio: 0.5, posY_ratio: 0.5, baseFontSize: 56, textColorChoice: "custom", textCustomHex: "#55aaff" })
                    }
                }
                Item {
                    x: 100; y: 100; width: 100; height: 100
                    EditableClock {
                        anchors.fill: parent
                        screenWidth: 100; screenHeight: 100; isEditMode: false
                        clockData: ({ id: "c15_m2", type: "clock", timeFormat: 10, posX_ratio: 0.5, posY_ratio: 0.5, baseFontSize: 56, textColorChoice: "custom", textCustomHex: "#ffaa00" })
                    }
                }
            }

            // ── Celda 16 (800, 0): Stencil mask con Loader false->true para LockGradientEffect ──
            Item {
                x: 800; y: 0; width: 200; height: 200
                Item {
                    id: c16Stencil; anchors.fill: parent; visible: false; layer.enabled: true
                    Item {
                        id: c16Body; anchors.fill: parent; visible: false
                        Rectangle { anchors.fill: parent; color: "#ffffff" }
                    }
                    ShaderEffectSource { id: c16BodyTex; anchors.fill: parent; visible: !testRoot.c16Active; live: true; sourceItem: c16Body }
                    Loader {
                        anchors.fill: parent
                        active: testRoot.c16Active
                        sourceComponent: Component {
                            LockGradientEffect {
                                anchors.fill: parent
                                source: c16BodyTex
                                gradientData: ({
                                    enabled: true, type: "linear",
                                    p0x: 0.5, p0y: 0.0, p1x: 0.5, p1y: 1.0, p2x: 1.0, p2y: 0.0,
                                    stops: [
                                        { pos: 0.0, isCustom: true, hex: "#ffffff", alpha: 1.0 },
                                        { pos: 1.0, isCustom: true, hex: "#ffffff", alpha: 0.0 }
                                    ]
                                })
                            }
                        }
                    }
                }
                Item {
                    anchors.fill: parent
                    layer.enabled: true
                    layer.effect: LockAlphaMaskEffect { maskSource: c16Stencil; inverted: 0.0 }
                    Rectangle { anchors.fill: parent; color: "#ff00aa" }
                }
            }

            // ── Celda 17 (800, 200): Caché compartida LockMaskFeatherEffect (hideSource:true) ──
            Item {
                x: 800; y: 200; width: 200; height: 200
                Image {
                    id: c17RawMask; anchors.fill: parent; visible: false; asynchronous: false
                    source: "data:image/svg+xml;utf8,<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\"><rect x=\"100\" y=\"0\" width=\"100\" height=\"200\" fill=\"white\"/></svg>"
                }
                Loader {
                    id: c17FeatherLoader; anchors.fill: parent; active: c17RawMask.status === Image.Ready
                    sourceComponent: Component {
                        LockMaskFeatherEffect {
                            anchors.fill: parent
                            maskItem: c17RawMask
                            featherPx: 25.0
                            mode: 0.0
                            live: false
                        }
                    }
                }
                ShaderEffectSource {
                    id: c17SharedFeather; anchors.fill: parent; visible: false; hideSource: true; live: true
                    sourceItem: c17FeatherLoader.item
                }
                Item {
                    id: c17Stencil; anchors.fill: parent; visible: false; layer.enabled: true
                    ShaderEffectSource { anchors.fill: parent; live: true; sourceItem: c17SharedFeather }
                }
                Item {
                    anchors.fill: parent
                    layer.enabled: true
                    layer.effect: LockAlphaMaskEffect { maskSource: c17Stencil; inverted: 1.0 }
                    Rectangle { anchors.fill: parent; color: "#00ff88" }
                }
            }

            // ── Celda 18 (800, 400): LockLiquidGlass con tintGradLoader inicial sin textura negra ──
            Item {
                x: 800; y: 400; width: 200; height: 200
                clip: true
                Rectangle {
                    id: c18Bg
                    x: 0; y: 0; width: 200; height: 200
                    color: "#222222"
                }
                LockLiquidGlass {
                    x: 10; y: 10; width: 180; height: 180
                    wallpaperItem: c18Bg
                    screenSize: Qt.size(200, 200)
                    centerPos: Qt.point(100, 100)
                    tintAmount: 0.80
                    tintGradient: ({
                        enabled: true, type: "linear",
                        p0x: 0.0, p0y: 0.5, p1x: 1.0, p1y: 0.5, p2x: 0.0, p2y: 1.0,
                        stops: [
                            { pos: 0.0, isCustom: true, hex: "#ff2200", alpha: 1.0 },
                            { pos: 1.0, isCustom: true, hex: "#0066ff", alpha: 1.0 }
                        ]
                    })
                }
            }

            Timer {
                interval: 450
                running: true
                repeat: false
                onTriggered: {
                    testRoot.grabToImage(function(result) {
                        var ok = result.saveToFile("/tmp/qs_test_grad_render.png")
                        console.log("[GradientTestHarness] grabToImage saved:", ok)
                        Qt.quit()
                    })
                }
            }
    }
}
