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
        screenWidth: 1920
        screenHeight: 1080
    }

    Component.onCompleted: {
        console.log("=== INICIANDO TESTS UNITARIOS: Lienzo Extendido y Elementos Fuera de Pantalla ===")
        runTests()
    }

    function runTests() {
        // ─────────────────────────────────────────────────────────────────────
        // TEST 1: Soporte de Coordenadas Negativas y Mayores a 1.0 sin Clamping
        // ─────────────────────────────────────────────────────────────────────
        console.log("Test 1: Soporte de Coordenadas Fuera de Pantalla...")
        es.objects = []
        es.addNewObject("shape")
        var obj = es.objects[0]
        if (!obj) {
            console.error("FAIL: No se pudo crear el objeto shape base")
            Qt.quit()
            return
        }

        // Asignar posición fuera de pantalla (izq superior y der inferior)
        es.selectObject(obj.id, false)
        es.posX_ratio = -0.35
        es.posY_ratio = 1.45
        es.syncToSelectedObject(true)

        var updatedObj = es.getObjectById(obj.id)
        if (updatedObj.posX_ratio > -0.30 || updatedObj.posY_ratio < 1.40) {
            console.error("FAIL: posX_ratio o posY_ratio fueron clampeados indebidamente! Obt: X=" + updatedObj.posX_ratio + " Y=" + updatedObj.posY_ratio)
            Qt.quit()
            return
        }
        console.log("PASS: Test 1 Coordenadas Fuera de Pantalla sin clamping exitoso.")

        // ─────────────────────────────────────────────────────────────────────
        // TEST 2: Preservación de Posiciones de Grupos Fuera de Pantalla
        // ─────────────────────────────────────────────────────────────────────
        console.log("Test 2: Preservación de Posición de Grupos Fuera de Pantalla...")
        es.objects = []
        es.addNewObject("password_input")
        var pwd = es.objects[0]
        var groupId = es.ensurePasswordShapesGroup(pwd.id)
        var grp = es.getObjectById(groupId)

        if (!grp || grp.posY_ratio <= 1.0) {
            console.error("FAIL: El grupo de formas de contraseña no se ubicó fuera del borde inferior de la pantalla. posY_ratio=" + (grp ? grp.posY_ratio : "null"))
            Qt.quit()
            return
        }

        var glyphs = es.resolvePasswordGlyphs(groupId)
        for (var i = 0; i < glyphs.length; i++) {
            var g = glyphs[i]
            if (g.posY_ratio <= 1.0 && (g.type !== "group" || g.posY_ratio <= 1.0)) {
                console.error("FAIL: El glifo " + g.name + " no heredó la posición fuera de pantalla: posY_ratio=" + g.posY_ratio)
                Qt.quit()
                return
            }
        }
        console.log("PASS: Test 2 Grupo fuera de pantalla y glifos consistentes exitoso.")

        // ─────────────────────────────────────────────────────────────────────
        // TEST 3: Posicionamiento Absoluto Jerárquico de Subgrupos sin Selección Previa
        // ─────────────────────────────────────────────────────────────────────
        console.log("Test 3: Posicionamiento Jerárquico de Subgrupos sin Selección Previa...")
        var subGroup = null
        for (var s = 0; s < glyphs.length; s++) {
            if (glyphs[s].type === "group") {
                subGroup = glyphs[s]
                break
            }
        }

        if (!subGroup) {
            console.error("FAIL: No se encontró subgrupo compuesto para verificar")
            Qt.quit()
            return
        }

        // Obtener hijos del subgrupo
        var subChildren = []
        for (var c = 0; c < es.objects.length; c++) {
            if (es.objects[c].groupId === subGroup.id) {
                subChildren.push(es.objects[c])
            }
        }

        for (var sc = 0; sc < subChildren.length; sc++) {
            var child = subChildren[sc]
            // El hijo debe estar ubicado fuera de pantalla igual que el subgrupo
            if (child.posY_ratio <= 1.0) {
                console.error("FAIL: El hijo del subgrupo " + child.name + " quedó en el centro de la pantalla antes de seleccionarse! posY_ratio=" + child.posY_ratio)
                Qt.quit()
                return
            }
        }
        console.log("PASS: Test 3 Subgrupos jerárquicos ubicados correctamente sin requerir selección.")

        console.log("ALL_CANVAS_OVERFLOW_TESTS_PASSED")
        Qt.quit()
    }
}
