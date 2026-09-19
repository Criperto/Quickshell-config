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
    }

    QtObject {
        id: mockContext
        property string currentText: ""
        property bool showFailure: false
        property bool unlockInProgress: false
    }

    Item {
        id: widgetContainer
        width: 400
        height: 100

        Loader {
            id: inputLoader
            active: false
            sourceComponent: Component {
                EditablePasswordInput {
                    id: testPasswordInput
                    objectData: es.selectedObject || (es.objects && es.objects.length > 0 ? es.objects[0] : null)
                    stateRef: es
                    context: mockContext
                    isEditMode: true
                    screenWidth: 1920
                    screenHeight: 1080
                }
            }
        }
    }

    Component {
        id: microRendererComp
        MicroShapeRenderer {
            glyphWidth: 14
            glyphHeight: 14
        }
    }

    Component.onCompleted: {
        console.log("=== INICIANDO TESTS UNITARIOS: Formas Custom de Contraseña y Subgrupos ===")
        runTests()
    }

    function runTests() {
        // ═════════════════════════════════════════════════════════════════════
        // TEST 1: Creación Automática del Grupo Especial
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 1: Creación Automática de Grupo Especial...")
        es.objects = []
        es.addNewObject("password_input")
        var pwdObj = es.objects[0]

        if (!pwdObj || pwdObj.type !== "password_input") {
            console.error("FAIL: No se creó el password_input base")
            Qt.quit()
            return
        }

        if (typeof es.ensurePasswordShapesGroup !== "function") {
            console.error("FAIL: es.ensurePasswordShapesGroup no está implementada en EditorState")
            Qt.quit()
            return
        }

        var shapesGroupId = es.ensurePasswordShapesGroup(pwdObj.id)
        if (!shapesGroupId) {
            console.error("FAIL: ensurePasswordShapesGroup no retornó un ID válido")
            Qt.quit()
            return
        }

        var specialGroup = es.getObjectById(shapesGroupId)
        if (!specialGroup || specialGroup.type !== "group" || !specialGroup.isPasswordShapesGroup) {
            console.error("FAIL: El grupo creado no tiene type='group' o isPasswordShapesGroup=true")
            Qt.quit()
            return
        }

        if (specialGroup.name !== "Formas de Contraseña") {
            console.error("FAIL: El nombre del grupo especial debió ser 'Formas de Contraseña', obtenido: " + specialGroup.name)
            Qt.quit()
            return
        }

        // Verificar vinculación en password_input
        pwdObj = es.getObjectById(pwdObj.id)
        if (!pwdObj.useCustomShapes || pwdObj.glyphGroupId !== shapesGroupId) {
            console.error("FAIL: password_input no vinculó useCustomShapes=true o glyphGroupId correcto")
            Qt.quit()
            return
        }

        // Idempotencia: llamar de nuevo no debe duplicar el grupo
        var prevCount = es.objects.length
        var secondId = es.ensurePasswordShapesGroup(pwdObj.id)
        if (secondId !== shapesGroupId || es.objects.length !== prevCount) {
            console.error("FAIL: ensurePasswordShapesGroup duplicó objetos en la segunda llamada!")
            Qt.quit()
            return
        }
        console.log("PASS: Test 1 Creación Automática de Grupo Especial completado.")

        // ═════════════════════════════════════════════════════════════════════
        // TEST 2: Resolución de Glifos de Primer Nivel
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 2: Resolución de Glifos de Primer Nivel...")
        if (typeof es.resolvePasswordGlyphs !== "function") {
            console.error("FAIL: es.resolvePasswordGlyphs no está implementada en EditorState")
            Qt.quit()
            return
        }

        var glyphs = es.resolvePasswordGlyphs(shapesGroupId)
        if (!glyphs || glyphs.length < 3) {
            console.error("FAIL: Se esperaban al menos 3 glifos iniciales en el grupo especial, obtenidos: " + (glyphs ? glyphs.length : 0))
            Qt.quit()
            return
        }

        // Verificar que todos los glifos resueltos pertenezcan directamente al grupo especial
        for (var g = 0; g < glyphs.length; g++) {
            if (glyphs[g].groupId !== shapesGroupId) {
                console.error("FAIL: Glifo de primer nivel tiene groupId incorrecto: " + glyphs[g].groupId)
                Qt.quit()
                return
            }
        }
        console.log("PASS: Test 2 Resolución de Glifos de Primer Nivel completado. Cantidad: " + glyphs.length)

        // ═════════════════════════════════════════════════════════════════════
        // TEST 3: Subgrupos Compuestos como un Glifo Único
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 3: Subgrupos Compuestos como un Glifo Único...")
        // Encontrar el subgrupo entre los glifos
        var compositeSubgroup = null
        for (var s = 0; s < glyphs.length; s++) {
            if (glyphs[s].type === "group") {
                compositeSubgroup = glyphs[s]
                break
            }
        }

        if (!compositeSubgroup) {
            console.error("FAIL: No se encontró un subgrupo compuesto inicial entre los glifos resueltos")
            Qt.quit()
            return
        }

        // Obtener hijos del subgrupo
        var subChildren = []
        for (var c = 0; c < es.objects.length; c++) {
            if (es.objects[c].groupId === compositeSubgroup.id) {
                subChildren.push(es.objects[c])
            }
        }

        if (subChildren.length < 2) {
            console.error("FAIL: El subgrupo compuesto debe tener al menos 2 formas hijas, encontradas: " + subChildren.length)
            Qt.quit()
            return
        }

        // Verificar que los hijos del subgrupo NO estén en la lista de glifos de primer nivel
        for (var sc = 0; sc < subChildren.length; sc++) {
            for (var gl = 0; gl < glyphs.length; gl++) {
                if (glyphs[gl].id === subChildren[sc].id) {
                    console.error("FAIL: El hijo del subgrupo " + subChildren[sc].id + " apareció como glifo de primer nivel!")
                    Qt.quit()
                    return
                }
            }
        }
        console.log("PASS: Test 3 Subgrupos Compuestos como Glifo Único completado.")

        // ═════════════════════════════════════════════════════════════════════
        // TEST 4: Distribución Cíclica y Aleatoria Determinista
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 4: Distribución Cíclica y Aleatoria Determinista...")
        if (typeof es.getGlyphForIndex !== "function") {
            console.error("FAIL: es.getGlyphForIndex no está implementada en EditorState")
            Qt.quit()
            return
        }

        // Modo cíclico
        var g0 = es.getGlyphForIndex(shapesGroupId, 0, "cycle")
        var g1 = es.getGlyphForIndex(shapesGroupId, 1, "cycle")
        var g2 = es.getGlyphForIndex(shapesGroupId, 2, "cycle")
        var g3 = es.getGlyphForIndex(shapesGroupId, glyphs.length, "cycle") // Debe volver al inicio

        if (!g0 || !g1 || !g2 || !g3) {
            console.error("FAIL: getGlyphForIndex retornó null en modo cíclico")
            Qt.quit()
            return
        }
        if (g0.id !== glyphs[0].id) {
            console.error("FAIL: g0 id debió ser " + glyphs[0].id + ", obtenido: " + g0.id)
            Qt.quit()
            return
        }
        if (g3.id !== glyphs[0].id) {
            console.error("FAIL: Modo cíclico no retornó al índice 0 para índice " + glyphs.length)
            Qt.quit()
            return
        }

        // Modo aleatorio determinista
        var r0_a = es.getGlyphForIndex(shapesGroupId, 0, "random")
        var r0_b = es.getGlyphForIndex(shapesGroupId, 0, "random")
        var r1 = es.getGlyphForIndex(shapesGroupId, 1, "random")

        if (r0_a.id !== r0_b.id) {
            console.error("FAIL: El modo aleatorio no es determinista para el mismo índice")
            Qt.quit()
            return
        }
        console.log("PASS: Test 4 Distribución Cíclica y Aleatoria Determinista completado.")

        // ═════════════════════════════════════════════════════════════════════
        // TEST 5: Renderizado Reactivo en EditablePasswordInput
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 5: Renderizado Reactivo en EditablePasswordInput...")
        es.selectObject(pwdObj.id, false)
        inputLoader.active = true
        var inputItem = inputLoader.item
        if (!inputItem) {
            console.error("FAIL: No se pudo instanciar EditablePasswordInput")
            Qt.quit()
            return
        }

        // Inicialmente con texto vacío: placeholder visible, glyphs no renderizados
        mockContext.currentText = ""
        if (!inputItem.placeholderVisible) {
            console.error("FAIL: placeholderVisible debió ser true con texto vacío")
            Qt.quit()
            return
        }

        // Al ingresar 4 caracteres:
        mockContext.currentText = "abcd"
        if (inputItem.placeholderVisible) {
            console.error("FAIL: placeholderVisible debió ser false con 'abcd'")
            Qt.quit()
            return
        }
        if (inputItem.dotsCount !== 4) {
            console.error("FAIL: dotsCount debió ser 4, obtenido: " + inputItem.dotsCount)
            Qt.quit()
            return
        }
        if (!inputItem.isCustomShapesActive) {
            console.error("FAIL: isCustomShapesActive debió ser true en EditablePasswordInput")
            Qt.quit()
            return
        }
        console.log("PASS: Test 5 Renderizado Reactivo en EditablePasswordInput completado.")

        // ═════════════════════════════════════════════════════════════════════
        // TEST 6: Restricción de Tipos en el Grupo Especial
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 6: Restricción de Tipos en el Grupo Especial...")
        if (typeof es.canAddToPasswordShapesGroup !== "function") {
            console.error("FAIL: es.canAddToPasswordShapesGroup no está implementada en EditorState")
            Qt.quit()
            return
        }

        if (!es.canAddToPasswordShapesGroup("shape")) {
            console.error("FAIL: canAddToPasswordShapesGroup('shape') debió ser true")
            Qt.quit()
            return
        }
        if (!es.canAddToPasswordShapesGroup("group")) {
            console.error("FAIL: canAddToPasswordShapesGroup('group') debió ser true")
            Qt.quit()
            return
        }
        if (es.canAddToPasswordShapesGroup("clock")) {
            console.error("FAIL: canAddToPasswordShapesGroup('clock') debió ser false")
            Qt.quit()
            return
        }
        if (es.canAddToPasswordShapesGroup("battery")) {
            console.error("FAIL: canAddToPasswordShapesGroup('battery') debió ser false")
            Qt.quit()
            return
        }
        if (es.canAddToPasswordShapesGroup("password_input")) {
            console.error("FAIL: canAddToPasswordShapesGroup('password_input') debió ser false")
            Qt.quit()
            return
        }
        console.log("PASS: Test 6 Restricción de Tipos completado.")

        // ═════════════════════════════════════════════════════════════════════
        // TEST 7: Desvinculación y Persistencia (Toggle OFF / ON)
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 7: Desvinculación y Persistencia...")
        if (typeof es.togglePasswordCustomShapes !== "function") {
            console.error("FAIL: es.togglePasswordCustomShapes no está implementada en EditorState")
            Qt.quit()
            return
        }

        es.togglePasswordCustomShapes(pwdObj.id, false)
        pwdObj = es.getObjectById(pwdObj.id)
        if (pwdObj.useCustomShapes !== false) {
            console.error("FAIL: useCustomShapes debió ser false tras togglePasswordCustomShapes(..., false)")
            Qt.quit()
            return
        }
        // El grupo especial debe seguir existiendo en el canvas para no perder el trabajo del usuario
        if (!es.getObjectById(shapesGroupId)) {
            console.error("FAIL: El grupo especial no debió borrarse al desactivar la opción")
            Qt.quit()
            return
        }

        // Volver a activar
        es.togglePasswordCustomShapes(pwdObj.id, true)
        pwdObj = es.getObjectById(pwdObj.id)
        if (pwdObj.useCustomShapes !== true || pwdObj.glyphGroupId !== shapesGroupId) {
            console.error("FAIL: No se reactivó correctamente el grupo existente")
            Qt.quit()
            return
        }
        // ═════════════════════════════════════════════════════════════════════
        // TEST 8: Jerarquías y Posicionamiento en Profundidad Arbitraria
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 8: Jerarquías y Posicionamiento en Profundidad Arbitraria...")
        es.objects = []
        es.screenWidth = 1920
        es.screenHeight = 1080

        var g1 = es.createObjectByType("group", "g1_root", "Grupo 1", 1)
        g1.posX_ratio = 0.5
        g1.posY_ratio = 0.5
        es.objects = [g1]

        var g2 = es.createObjectByType("group", "g2_mid", "Grupo 2", 2)
        g2.groupId = "g1_root"
        g2.groupOffsetX = 100
        g2.groupOffsetY = 50
        es.objects = es.objects.concat([g2])

        var g3 = es.createObjectByType("group", "g3_leaf", "Grupo 3", 3)
        g3.groupId = "g2_mid"
        g3.groupOffsetX = 50
        g3.groupOffsetY = 20
        es.objects = es.objects.concat([g3])

        var s1 = es.createObjectByType("shape", "s1_deep", "Forma Anidada", 4)
        s1.groupId = "g3_leaf"
        s1.groupOffsetX = 10
        s1.groupOffsetY = 5
        es.objects = es.objects.concat([s1])

        var s1World = es.getObjectWorldCenter(s1)
        var expectedX = 960 + 100 + 50 + 10 // 1120
        var expectedY = 540 + 50 + 20 + 5   // 615

        if (Math.abs(s1World.x - expectedX) > 1 || Math.abs(s1World.y - expectedY) > 1) {
            console.error("FAIL: getObjectWorldCenter en profundidad 3 falló. Esperado: (" + expectedX + "," + expectedY + "), Obtenido: (" + s1World.x + "," + s1World.y + ")")
            Qt.quit()
            return
        }

        // Prevención de ciclos: intentar meter g1 dentro de g3
        es.addToGroup("g1_root", "g3_leaf")
        g1 = es.getObjectById("g1_root")
        if (g1.groupId === "g3_leaf") {
            console.error("FAIL: addToGroup permitió crear un ciclo (g1 dentro de su descendiente g3)")
            Qt.quit()
            return
        }

        // getAvailableGroups con exclusión de descendientes
        var avail = es.getAvailableGroups("g2_mid")
        for (var a = 0; a < avail.length; a++) {
            if (avail[a].id === "g2_mid" || avail[a].id === "g3_leaf") {
                console.error("FAIL: getAvailableGroups retornó el propio grupo o un descendiente!")
                Qt.quit()
                return
            }
        }
        console.log("PASS: Test 8 Jerarquías y Posicionamiento en Profundidad Arbitraria completado.")

        // ═════════════════════════════════════════════════════════════════════
        // TEST 9: Desagrupado Recursivo y Re-emparentamiento
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 9: Desagrupado Recursivo y Re-emparentamiento...")
        es.ungroupObject("g2_mid")
        g3 = es.getObjectById("g3_leaf")
        if (!g3) {
            console.error("FAIL: g3_leaf desapareció al desagrupar g2_mid")
            Qt.quit()
            return
        }
        if (g3.groupId !== "g1_root") {
            console.error("FAIL: g3_leaf debió re-emparentarse a g1_root, obtenido: " + g3.groupId)
            Qt.quit()
            return
        }
        // La posición de mundo debe conservarse tras el desagrupado
        s1 = es.getObjectById("s1_deep")
        var s1AfterUngroup = es.getObjectWorldCenter(s1)
        if (Math.abs(s1AfterUngroup.x - expectedX) > 1 || Math.abs(s1AfterUngroup.y - expectedY) > 1) {
            console.error("FAIL: La posición de mundo de s1 varió tras el desagrupado: (" + s1AfterUngroup.x + "," + s1AfterUngroup.y + ")")
            Qt.quit()
            return
        }
        console.log("PASS: Test 9 Desagrupado Recursivo completado.")

        // ═════════════════════════════════════════════════════════════════════
        // TEST 10: Glifos por Defecto Visibles (textColorChoice: 'color15')
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 10: Glifos por Defecto Visibles...")
        es.objects = []
        var specialGrpId = es.createSpecialPasswordShapesGroup(null)
        var spObjects = es.objects
        for (var oIdx = 0; oIdx < spObjects.length; oIdx++) {
            var item = spObjects[oIdx]
            if (item.type === "shape") {
                if (item.textColorChoice !== "color15") {
                    console.error("FAIL: La forma " + item.name + " (" + item.id + ") tiene textColorChoice: " + item.textColorChoice + " en lugar de 'color15'")
                    Qt.quit()
                    return
                }
            }
        }
        console.log("PASS: Test 10 Glifos por Defecto Visibles completado.")

        // ═════════════════════════════════════════════════════════════════════
        // TEST 11: Fidelidad Geométrica y Escalado Proporcional en MicroShapeRenderer
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 11: Fidelidad Geométrica y Escalado Proporcional en MicroShapeRenderer...")
        var capsuleShape = {
            id: "test_capsule",
            type: "shape",
            shapeType: "rectangle",
            baseWidth: 260,
            baseHeight: 140,
            rotation: 45,
            radiusUniform: 68.1,
            scaleX: 1.0,
            scaleY: 1.0,
            uniformScale: 1.0
        }

        var rCapsule = microRendererComp.createObject(testRoot, { shapeData: capsuleShape, glyphWidth: 14, glyphHeight: 14 })
        if (!rCapsule) {
            console.error("FAIL: No se pudo instanciar MicroShapeRenderer para la cápsula")
            Qt.quit()
            return
        }

        // rotBBoxW y rotBBoxH deben ser mayores a baseWidth y baseHeight por los 45°
        if (rCapsule.rotBBoxW <= 260 || rCapsule.rotBBoxH <= 140) {
            console.error("FAIL: rotBBox no calculó el bounding box rotado. rotBBoxW: " + rCapsule.rotBBoxW)
            Qt.quit()
            return
        }

        // La relación de aspecto debe preservarse: renderW != renderH (260/140 ≈ 1.857)
        var aspect = rCapsule.renderW / rCapsule.renderH
        var expectedAspect = 260 / 140
        if (Math.abs(aspect - expectedAspect) > 0.05) {
            console.error("FAIL: MicroShapeRenderer no preservó la relación de aspecto del rectángulo. Esperado: " + expectedAspect + ", obtenido: " + aspect)
            Qt.quit()
            return
        }

        // El fitScale debe asegurar que el bounding box rotado quepa en 14x14
        var maxDim = Math.max(rCapsule.rotBBoxW * rCapsule.fitScale, rCapsule.rotBBoxH * rCapsule.fitScale)
        if (maxDim > 14.01) {
            console.error("FAIL: La forma rotada excede el slot de 14x14: " + maxDim)
            Qt.quit()
            return
        }

        rCapsule.destroy()

        // Prueba con estrella (proporción de radio de esquinas)
        var starShape = {
            id: "test_star",
            type: "shape",
            shapeType: "star",
            baseWidth: 160,
            baseHeight: 160,
            starRadius: 28,
            starPoints: 5,
            starRatio: 0.382
        }
        var rStar = microRendererComp.createObject(testRoot, { shapeData: starShape, glyphWidth: 14, glyphHeight: 14 })
        if (!rStar) {
            console.error("FAIL: No se pudo instanciar MicroShapeRenderer para la estrella")
            Qt.quit()
            return
        }
        var expectedStarFit = 14.0 / 160.0
        if (Math.abs(rStar.fitScale - expectedStarFit) > 0.01) {
            console.error("FAIL: fitScale de estrella incorrecto: " + rStar.fitScale + " esperado: " + expectedStarFit)
            Qt.quit()
            return
        }
        rStar.destroy()
        console.log("PASS: Test 11 Fidelidad Geométrica y Escalado Proporcional completado.")

        // ═════════════════════════════════════════════════════════════════════
        // TEST 12: Ajuste de Centrado Vertical y Horizontal en Glifos
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 12: Ajuste de Centrado Vertical y Horizontal en Glifos...")
        es.objects = []
        var testSpecialId = es.ensurePasswordShapesGroup("mock_pwd_id")
        var triObj = es.createObjectByType("shape", "test_tri_glyph", "Triángulo Glifo", 10)
        triObj.shapeType = "triangle"
        triObj.groupId = testSpecialId
        triObj.glyphOffsetY = 1.8
        triObj.glyphOffsetX = -0.5
        es.objects = es.objects.concat([triObj])

        if (!es.isInsidePasswordGroup(triObj.id)) {
            console.error("FAIL: isInsidePasswordGroup retornó false para un elemento dentro de Formas de Contraseña")
            Qt.quit()
            return
        }

        es.selectObject(triObj.id, false)
        if (!es.isSelectedInPasswordGroup) {
            console.error("FAIL: isSelectedInPasswordGroup debió ser true")
            Qt.quit()
            return
        }
        if (Math.abs(es.glyphOffsetY - 1.8) > 0.01 || Math.abs(es.glyphOffsetX - (-0.5)) > 0.01) {
            console.error("FAIL: syncFromSelectedObject no sincronizó glyphOffsetY o glyphOffsetX correctamente")
            Qt.quit()
            return
        }

        // Modificar desde EditorState y verificar sincronización al objeto
        es.glyphOffsetY = 2.5
        es.glyphOffsetX = 1.0
        es.syncToSelectedObject(true)
        var updatedTri = es.getObjectById("test_tri_glyph")
        if (Math.abs(updatedTri.glyphOffsetY - 2.5) > 0.01 || Math.abs(updatedTri.glyphOffsetX - 1.0) > 0.01) {
            console.error("FAIL: syncToSelectedObject no persistió glyphOffsetY/X en el objeto: " + updatedTri.glyphOffsetY)
            Qt.quit()
            return
        }

        // Verificar cálculo en MicroShapeRenderer (a 16px base)
        var rOffset16 = microRendererComp.createObject(testRoot, { shapeData: updatedTri, glyphWidth: 16, glyphHeight: 16 })
        if (Math.abs(rOffset16.effOffsetY - 2.5) > 0.01 || Math.abs(rOffset16.effOffsetX - 1.0) > 0.01) {
            console.error("FAIL: MicroShapeRenderer no calculó effOffsetY/X a 16px: " + rOffset16.effOffsetY)
            Qt.quit()
            return
        }
        rOffset16.destroy()

        // Verificar escalado proporcional en MicroShapeRenderer (a 32px: 2.5 * 2 = 5.0)
        var rOffset32 = microRendererComp.createObject(testRoot, { shapeData: updatedTri, glyphWidth: 32, glyphHeight: 32 })
        if (Math.abs(rOffset32.effOffsetY - 5.0) > 0.01 || Math.abs(rOffset32.effOffsetX - 2.0) > 0.01) {
            console.error("FAIL: MicroShapeRenderer no escaló proporcionalmente effOffsetY a 32px: " + rOffset32.effOffsetY)
            Qt.quit()
            return
        }
        rOffset32.destroy()
        console.log("PASS: Test 12 Ajuste de Centrado Vertical y Horizontal completado.")

        console.log("ALL_PASSWORD_CUSTOM_SHAPES_TESTS_PASSED")
        Qt.quit()
    }
}
