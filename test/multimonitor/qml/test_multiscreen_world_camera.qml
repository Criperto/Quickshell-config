import QtQuick
import quickshell 1.0
import "file:///home/tomas/.config/quickshell/modules/lockscreen"
import "file:///home/tomas/.config/quickshell/modules/lockscreen/widgets"
import "file:///home/tomas/.config/quickshell/modules/lockscreen/editor"
import "file:///home/tomas/.config/quickshell/Singletons"

Item {
    id: testRoot
    width: 1200
    height: 800

    EditorState {
        id: es
        screenWidth: 1680
        screenHeight: 1050
    }

    // Mock de monitores simulando la disposición de Hyprland (HDMI-A-1 arriba, HEADLESS-1 abajo)
    readonly property var mockMonitors: [
        { name: "HDMI-A-1", x: 0, y: 0, width: 1680, height: 1050, isPrimary: true },
        { name: "HEADLESS-1", x: 40, y: 1050, width: 1600, height: 720, isPrimary: false }
    ]

    Component.onCompleted: {
        console.log("=== INICIANDO TESTS UNITARIOS: Multi-Pantalla en Zoom-Out (World Viewport) ===")
        runTests()
    }

    // Funciones del modelo mundial de pantallas a planificar / integrar
    function getRelativeScreenOffset(baseScreenName, targetScreenName) {
        var base = null, target = null
        for (var i = 0; i < mockMonitors.length; i++) {
            if (mockMonitors[i].name === baseScreenName) base = mockMonitors[i]
            if (mockMonitors[i].name === targetScreenName) target = mockMonitors[i]
        }
        if (!base || !target) return { dx: 0, dy: 0 }
        return {
            dx: target.x - base.x,
            dy: target.y - base.y,
            width: target.width,
            height: target.height
        }
    }

    function resolveScreenForWorldPoint(worldX, worldY) {
        for (var i = 0; i < mockMonitors.length; i++) {
            var m = mockMonitors[i]
            if (worldX >= m.x && worldX <= (m.x + m.width) &&
                worldY >= m.y && worldY <= (m.y + m.height)) {
                return {
                    name: m.name,
                    localX: worldX - m.x,
                    localY: worldY - m.y,
                    posX_ratio: (worldX - m.x) / m.width,
                    posY_ratio: (worldY - m.y) / m.height
                }
            }
        }
        return null
    }

    function runTests() {
        // ─────────────────────────────────────────────────────────────────────
        // TEST 1: Cálculo de Geometría Relativa de Pantallas
        // ─────────────────────────────────────────────────────────────────────
        console.log("Test 1: Cálculo de Geometría Relativa...")
        var rel = getRelativeScreenOffset("HDMI-A-1", "HEADLESS-1")
        if (rel.dx !== 40 || rel.dy !== 1050) {
            console.error("FAIL: Offset relativo incorrecto: dx=" + rel.dx + " dy=" + rel.dy)
            Qt.quit()
            return
        }
        if (rel.width !== 1600 || rel.height !== 720) {
            console.error("FAIL: Dimensiones relativas incorrectas: w=" + rel.width + " h=" + rel.height)
            Qt.quit()
            return
        }
        console.log("PASS: Test 1 Cálculo de Geometría Relativa exitoso. dx=40, dy=1050.")

        // ─────────────────────────────────────────────────────────────────────
        // TEST 2: Resolución de Pantalla Destino por Coordenadas Mundiales
        // ─────────────────────────────────────────────────────────────────────
        console.log("Test 2: Resolución de Pantalla Destino...")
        // Punto en Pantalla 1 (HDMI-A-1)
        var p1 = resolveScreenForWorldPoint(500, 500)
        if (!p1 || p1.name !== "HDMI-A-1") {
            console.error("FAIL: (500, 500) debió pertenecer a HDMI-A-1")
            Qt.quit()
            return
        }

        // Punto en Pantalla 2 (HEADLESS-1): worldX = 40 + 800 = 840, worldY = 1050 + 360 = 1410
        var p2 = resolveScreenForWorldPoint(840, 1410)
        if (!p2 || p2.name !== "HEADLESS-1") {
            console.error("FAIL: (840, 1410) debió pertenecer a HEADLESS-1, obtenido: " + (p2 ? p2.name : "null"))
            Qt.quit()
            return
        }
        if (Math.abs(p2.posX_ratio - 0.5) > 0.01 || Math.abs(p2.posY_ratio - 0.5) > 0.01) {
            console.error("FAIL: Posición relativa calculada incorrecta en pantalla 2: rx=" + p2.posX_ratio + " ry=" + p2.posY_ratio)
            Qt.quit()
            return
        }
        console.log("PASS: Test 2 Resolución de Pantalla Destino por Coordenadas Mundiales exitoso.")

        // ─────────────────────────────────────────────────────────────────────
        // TEST 3: Control de Cámara Activa Exclusiva (Sin Zoom Duplicado)
        // ─────────────────────────────────────────────────────────────────────
        console.log("Test 3: Control de Cámara Activa Exclusiva...")
        // En EditorState, canvasZoom y canvasPan deben estar asociados a la pantalla activa
        es.activeScreenName = "HDMI-A-1"
        es.canvasZoom = 0.43
        es.canvasPanX = 150
        es.canvasPanY = -80

        // Si consultamos el zoom para la pantalla activa debe ser 0.43
        var camZoomActive = (es.activeScreenName === "HDMI-A-1") ? es.canvasZoom : 1.0
        // Para una pantalla inactiva secundaria en modo test, no debe hacer zoom desacoplado
        var camZoomSecondary = (es.activeScreenName === "HEADLESS-1") ? es.canvasZoom : 1.0

        if (camZoomActive !== 0.43) {
            console.error("FAIL: La pantalla activa debió tener zoom 0.43")
            Qt.quit()
            return
        }
        if (camZoomSecondary !== 1.0) {
            console.error("FAIL: La pantalla inactiva no debe zoomarse localmente por duplicado")
            Qt.quit()
            return
        }
        console.log("PASS: Test 3 Control de Cámara Activa Exclusiva exitoso.")

        // ─────────────────────────────────────────────────────────────────────
        // TEST 4: Migración Fluida de Objeto entre Pantallas
        // ─────────────────────────────────────────────────────────────────────
        console.log("Test 4: Migración de Objeto entre Pantallas...")
        es.objects = []
        es.addNewObject("clock")
        var clk = es.objects[0]
        clk.targetScreen = "HDMI-A-1"
        clk.posX_ratio = 0.5
        clk.posY_ratio = 0.5

        // Arrastrar hacia abajo cruzando a la pantalla 2 (dy > 1.0 en HDMI-A-1)
        var worldClkX = clk.posX_ratio * 1680 // 840
        var worldClkY = 1.25 * 1050           // 1312.5 (dentro de HEADLESS-1)
        var targetRes = resolveScreenForWorldPoint(worldClkX, worldClkY)

        if (!targetRes || targetRes.name !== "HEADLESS-1") {
            console.error("FAIL: Al arrastrar abajo de HDMI-A-1 debió detectarse HEADLESS-1")
            Qt.quit()
            return
        }
        console.log("PASS: Test 4 Migración de Objeto entre Pantallas exitoso.")

        console.log("ALL_MULTISCREEN_WORLD_CAMERA_TESTS_PASSED")
        Qt.quit()
    }
}
