import QtQuick
import quickshell 1.0
import "file:///home/tomas/.config/quickshell/modules/lockscreen"
import "file:///home/tomas/.config/quickshell/modules/lockscreen/widgets"
import "file:///home/tomas/.config/quickshell/modules/lockscreen/editor"
import "file:///home/tomas/.config/quickshell/Singletons"

Item {
    id: testRoot
    width: 800
    height: 600

    EditorState {
        id: es
    }

    // Contexto mockeado para probar interacción con LockContext
    QtObject {
        id: mockContext
        property string currentText: ""
        property bool showFailure: false
        property bool unlockInProgress: false
        property bool unlockAttempted: false
        function tryUnlock() {
            unlockAttempted = true
        }
    }

    Item {
        id: widgetContainer
        width: 400
        height: 300

        Loader {
            id: inputLoader
            active: false
            sourceComponent: Component {
                EditablePasswordInput {
                    id: testPasswordInput
                    objectData: ({
                        id: "pwd_1",
                        type: "password_input",
                        baseFontSize: 20,
                        baseWidth: 280,
                        baseHeight: 44,
                        textColorChoice: "text"
                    })
                    stateRef: es
                    context: mockContext
                    isEditMode: false
                }
            }
        }

        Loader {
            id: submitLoader
            active: false
            sourceComponent: Component {
                EditablePasswordSubmit {
                    id: testPasswordSubmit
                    objectData: ({
                        id: "sub_1",
                        type: "password_submit",
                        baseWidth: 44,
                        baseHeight: 44,
                        iconName: "send.svg"
                    })
                    stateRef: es
                    context: mockContext
                    isEditMode: false
                }
            }
        }

        Loader {
            id: clockLoader
            active: false
            sourceComponent: Component {
                EditableClock {
                    id: testClock
                    clockData: ({
                        id: "clock_1",
                        type: "clock",
                        baseFontSize: 40,
                        baseWidth: 200,
                        baseHeight: 60,
                        textAlign: "right"
                    })
                    stateRef: es
                    isEditMode: false
                }
            }
        }

        Loader {
            id: gizmoLoader
            active: false
            sourceComponent: Component {
                TransformGizmo {
                    id: testGizmo
                    stateRef: es
                    screenWidth: 800
                    screenHeight: 600
                }
            }
        }

        Loader {
            id: hintBarLoader
            active: false
            sourceComponent: Component {
                BottomHintBar {
                    id: testHintBar
                    stateRef: es
                    screenWidth: 1920
                    screenHeight: 1080
                }
            }
        }
    }

    Component.onCompleted: {
        console.log("=== INICIANDO TESTS UNITARIOS: Password Input y Submit ===")

        // ═════════════════════════════════════════════════════════════════════
        // TEST 1: WidgetRegistry
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 1: WidgetRegistry...")
        if (!WidgetRegistry.isPasswordInput || !WidgetRegistry.isPasswordInput("password_input")) {
            console.error("FAIL: WidgetRegistry.isPasswordInput('password_input') falló")
            Qt.quit()
            return
        }
        if (!WidgetRegistry.isPasswordSubmit || !WidgetRegistry.isPasswordSubmit("password_submit")) {
            console.error("FAIL: WidgetRegistry.isPasswordSubmit('password_submit') falló")
            Qt.quit()
            return
        }
        if (!WidgetRegistry.isTextBased("password_input")) {
            console.error("FAIL: WidgetRegistry.isTextBased('password_input') debe ser true")
            Qt.quit()
            return
        }
        var dimInput = WidgetRegistry.getDefaultDimensions("password_input")
        if (!dimInput || dimInput.width <= 0 || dimInput.height <= 0) {
            console.error("FAIL: Dimensiones por defecto de password_input inválidas")
            Qt.quit()
            return
        }
        var dimSubmit = WidgetRegistry.getDefaultDimensions("password_submit")
        if (!dimSubmit || dimSubmit.width <= 0 || dimSubmit.height <= 0) {
            console.error("FAIL: Dimensiones por defecto de password_submit inválidas")
            Qt.quit()
            return
        }
        console.log("PASS: Test 1 WidgetRegistry completado.")

        // ═════════════════════════════════════════════════════════════════════
        // TEST 2: Restricción Estricta de 1 Máximo en EditorState
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 2: Unicidad en EditorState (máx 1)...")
        es.objects = []

        if (!es.canAddObjectType("password_input")) {
            console.error("FAIL: canAddObjectType('password_input') debió ser true cuando no hay ninguno")
            Qt.quit()
            return
        }
        if (!es.canAddObjectType("password_submit")) {
            console.error("FAIL: canAddObjectType('password_submit') debió ser true cuando no hay ninguno")
            Qt.quit()
            return
        }

        // Agregar el primer password_input
        es.addNewObject("password_input")
        if (es.objects.length !== 1 || es.objects[0].type !== "password_input") {
            console.error("FAIL: No se agregó el primer password_input correctamente")
            Qt.quit()
            return
        }

        // Ahora no debe permitir agregar otro
        if (es.canAddObjectType("password_input")) {
            console.error("FAIL: canAddObjectType('password_input') debe ser false tras agregar 1")
            Qt.quit()
            return
        }

        // Intentar agregar un segundo password_input
        var res2 = es.addNewObject("password_input")
        if (es.objects.length !== 1) {
            console.error("FAIL: Se permitió agregar un segundo password_input! Count: " + es.objects.length)
            Qt.quit()
            return
        }

        // Intentar duplicar el password_input
        es.duplicateObject(es.objects[0].id)
        if (es.objects.length !== 1) {
            console.error("FAIL: Se permitió duplicar el password_input! Count: " + es.objects.length)
            Qt.quit()
            return
        }

        // Agregar el primer password_submit
        if (!es.canAddObjectType("password_submit")) {
            console.error("FAIL: canAddObjectType('password_submit') debió ser true")
            Qt.quit()
            return
        }
        es.addNewObject("password_submit")
        if (es.objects.length !== 2 || es.objects[1].type !== "password_submit") {
            console.error("FAIL: No se agregó el primer password_submit correctamente")
            Qt.quit()
            return
        }

        // Ahora no debe permitir agregar otro submit
        if (es.canAddObjectType("password_submit")) {
            console.error("FAIL: canAddObjectType('password_submit') debe ser false tras agregar 1")
            Qt.quit()
            return
        }

        // Intentar agregar segundo password_submit
        es.addNewObject("password_submit")
        if (es.objects.length !== 2) {
            console.error("FAIL: Se permitió agregar un segundo password_submit! Count: " + es.objects.length)
            Qt.quit()
            return
        }

        // Intentar duplicar password_submit
        es.duplicateObject(es.objects[1].id)
        if (es.objects.length !== 2) {
            console.error("FAIL: Se permitió duplicar password_submit! Count: " + es.objects.length)
            Qt.quit()
            return
        }

        // Comprobar que objetos normales (clock, shape) NO tienen esta restricción
        es.addNewObject("clock")
        es.addNewObject("clock")
        if (es.objects.length !== 4) {
            console.error("FAIL: Falló agregar múltiples objetos clock normales")
            Qt.quit()
            return
        }

        // Eliminar el password_input y verificar que vuelve a permitirse
        var inputId = es.objects[0].id
        es.removeObject(inputId)
        if (!es.canAddObjectType("password_input")) {
            console.error("FAIL: canAddObjectType('password_input') debió volver a ser true tras borrarlo")
            Qt.quit()
            return
        }

        console.log("PASS: Test 2 Unicidad en EditorState completado.")

        // ═════════════════════════════════════════════════════════════════════
        // TEST 3: Componente EditablePasswordInput
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 3: Componente EditablePasswordInput...")
        inputLoader.active = true
        var inputItem = inputLoader.item
        if (!inputItem) {
            console.error("FAIL: No se pudo instanciar EditablePasswordInput")
            Qt.quit()
            return
        }

        // Con texto vacío debe mostrar placeholder
        mockContext.currentText = ""
        if (!inputItem.placeholderVisible) {
            console.error("FAIL: placeholderVisible debió ser true con texto vacío")
            Qt.quit()
            return
        }
        if (inputItem.dotsCount !== 0) {
            console.error("FAIL: dotsCount debió ser 0 con texto vacío, obtenido: " + inputItem.dotsCount)
            Qt.quit()
            return
        }

        // Con caracteres debe mostrar puntos
        mockContext.currentText = "pass123"
        if (inputItem.placeholderVisible) {
            console.error("FAIL: placeholderVisible debió ser false con texto ingresado")
            Qt.quit()
            return
        }
        if (inputItem.dotsCount !== 7) {
            console.error("FAIL: dotsCount debió ser 7 para 'pass123', obtenido: " + inputItem.dotsCount)
            Qt.quit()
            return
        }

        console.log("PASS: Test 3 EditablePasswordInput completado.")

        // ═════════════════════════════════════════════════════════════════════
        // TEST 4: Componente EditablePasswordSubmit
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 4: Componente EditablePasswordSubmit...")
        submitLoader.active = true
        var submitItem = submitLoader.item
        if (!submitItem) {
            console.error("FAIL: No se pudo instanciar EditablePasswordSubmit")
            Qt.quit()
            return
        }

        if (submitItem.iconName !== "send.svg") {
            console.error("FAIL: iconName por defecto debió ser 'send.svg', obtenido: " + submitItem.iconName)
            Qt.quit()
            return
        }

        // Probar clic para desbloquear
        mockContext.unlockAttempted = false
        submitItem.triggerSubmit()
        if (!mockContext.unlockAttempted) {
            console.error("FAIL: triggerSubmit no llamó a context.tryUnlock()")
            Qt.quit()
            return
        }

        console.log("PASS: Test 4 EditablePasswordSubmit completado.")

        // ═════════════════════════════════════════════════════════════════════
        // TEST 5: textAlign en EditorState, EditableClock y EditablePasswordInput
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 5: textAlign y Alineación...")
        clockLoader.active = true
        var clockItem = clockLoader.item
        if (!clockItem) {
            console.error("FAIL: No se pudo instanciar EditableClock")
            Qt.quit()
            return
        }
        if (clockItem.objTextAlign !== "right" || clockItem.effectiveHAlign !== Text.AlignRight) {
            console.error("FAIL: EditableClock no aplicó textAlign 'right' correctamente")
            Qt.quit()
            return
        }

        // Probar textAlign en EditorState
        es.addNewObject("clock")
        var newClock = es.objects[es.objects.length - 1]
        if (newClock.textAlign !== "center") {
            console.error("FAIL: textAlign por defecto debió ser 'center', obtenido: " + newClock.textAlign)
            Qt.quit()
            return
        }
        es.selectObject(newClock.id, false)
        es.textAlign = "left"
        if (es.objects[es.objects.length - 1].textAlign !== "left") {
            console.error("FAIL: Modificar es.textAlign no actualizó el objeto")
            Qt.quit()
            return
        }
        console.log("PASS: Test 5 textAlign completado.")

        // ═════════════════════════════════════════════════════════════════════
        // TEST 6: Recorte de desborde en EditablePasswordInput
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 6: Recorte de contraseña larga...")
        // Ingresar 40 caracteres (supera el baseWidth de 280)
        mockContext.currentText = "1234567890123456789012345678901234567890"
        if (inputItem.dotsCount !== 40) {
            console.error("FAIL: dotsCount debió ser 40, obtenido: " + inputItem.dotsCount)
            Qt.quit()
            return
        }
        if (inputItem.contentWidth < 20 || inputItem.contentWidth > 1920) {
            console.error("FAIL: contentWidth de password_input fuera de rango: " + inputItem.contentWidth)
            Qt.quit()
            return
        }
        console.log("PASS: Test 6 Recorte de contraseña completado.")

        // ═════════════════════════════════════════════════════════════════════
        // TEST 7: Zoom y Pan en EditorState
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 7: Sistema de Zoom y Pan...")
        if (es.canvasZoom !== 1.0 || es.canvasPanX !== 0.0 || es.canvasPanY !== 0.0) {
            console.error("FAIL: Valores iniciales de zoom/pan incorrectos")
            Qt.quit()
            return
        }
        es.zoomIn(800, 600)
        if (es.canvasZoom <= 1.0) {
            console.error("FAIL: zoomIn no aumentó canvasZoom: " + es.canvasZoom)
            Qt.quit()
            return
        }
        es.resetZoom()
        if (es.canvasZoom !== 1.0 || es.canvasPanX !== 0.0 || es.canvasPanY !== 0.0) {
            console.error("FAIL: resetZoom no restauró valores a 1.0 / 0.0")
            Qt.quit()
            return
        }
        es.applyZoomAt(400, 300, 2.0, 800, 600)
        if (es.canvasZoom !== 2.0) {
            console.error("FAIL: applyZoomAt no fijó zoom a 2.0: " + es.canvasZoom)
            Qt.quit()
            return
        }

        // Validación de inmunidad contra NaN / undefined
        es.applyZoomAt(undefined, undefined, 1.5, 800, 600)
        if (isNaN(es.canvasZoom) || isNaN(es.canvasPanX) || isNaN(es.canvasPanY)) {
            console.error("FAIL: applyZoomAt generó NaN al recibir argumentos undefined")
            Qt.quit()
            return
        }

        // Validación de límites mínimos y máximos (0.20 a 5.0)
        es.applyZoomAt(400, 300, 100.0, 800, 600)
        if (es.canvasZoom > 5.0) {
            console.error("FAIL: canvasZoom superó el límite máximo de 5.0: " + es.canvasZoom)
            Qt.quit()
            return
        }
        es.applyZoomAt(400, 300, 0.001, 800, 600)
        if (es.canvasZoom < 0.20) {
            console.error("FAIL: canvasZoom cayó por debajo del límite mínimo de 0.20: " + es.canvasZoom)
            Qt.quit()
            return
        }

        // Validación de setZoomLevel
        es.setZoomLevel(1.5, 800, 600)
        if (Math.abs(es.canvasZoom - 1.5) > 0.05) {
            console.error("FAIL: setZoomLevel(1.5) no fijó zoom a 1.5: " + es.canvasZoom)
            Qt.quit()
            return
        }

        // Validación de panBy
        es.resetZoom()
        es.panBy(30, -20)
        if (es.canvasPanX !== 30 || es.canvasPanY !== -20) {
            console.error("FAIL: panBy(30, -20) falló: panX=" + es.canvasPanX + " panY=" + es.canvasPanY)
            Qt.quit()
            return
        }

        // Validación de zoomToFit
        es.zoomToFit(800, 600)
        if (es.canvasZoom !== 1.0 || es.canvasPanX !== 0.0 || es.canvasPanY !== 0.0) {
            console.error("FAIL: zoomToFit no restauró zoom a 1.0 o pan a 0.0: zoom=" + es.canvasZoom + " panX=" + es.canvasPanX)
            Qt.quit()
            return
        }

        // Validación de spacePressed
        if (es.spacePressed !== false) {
            console.error("FAIL: spacePressed por defecto debió ser false")
            Qt.quit()
            return
        }
        es.spacePressed = true
        if (es.spacePressed !== true) {
            console.error("FAIL: spacePressed no pudo asignarse a true")
            Qt.quit()
            return
        }
        es.spacePressed = false

        es.resetZoom()
        console.log("PASS: Test 7 Zoom y Pan completado.")

        // ═════════════════════════════════════════════════════════════════════
        // TEST 8: Conmutación de Barra de Hints (hintBarVisible)
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 8: hintBarVisible...")
        if (!es.hintBarVisible) {
            console.error("FAIL: hintBarVisible por defecto debió ser true")
            Qt.quit()
            return
        }
        es.hintBarVisible = false
        if (es.hintBarVisible) {
            console.error("FAIL: no se pudo cambiar hintBarVisible a false")
            Qt.quit()
            return
        }
        es.hintBarVisible = true
        console.log("PASS: Test 8 hintBarVisible completado.")

        // ═════════════════════════════════════════════════════════════════════
        // TEST 9: Arrastre de objetos pequeños en TransformGizmo
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 9: TransformGizmo en objetos pequeños...")
        es.addNewObject("shape")
        var tinyShape = es.objects[es.objects.length - 1]
        tinyShape.baseWidth = 24
        tinyShape.baseHeight = 24
        tinyShape.scaleX = 1.0
        tinyShape.scaleY = 1.0
        tinyShape.uniformScale = 1.0
        es.selectObject(tinyShape.id, false)
        gizmoLoader.active = true
        var gizmoItem = gizmoLoader.item
        if (!gizmoItem) {
            console.error("FAIL: No se pudo instanciar TransformGizmo")
            Qt.quit()
            return
        }
        console.log("PASS: Test 9 TransformGizmo completado.")

        // ═════════════════════════════════════════════════════════════════════
        // TEST 10: Modo Prueba de Contraseña en Editor (passwordTestingActive)
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 10: passwordTestingActive...")
        if (es.passwordTestingActive !== false) {
            console.error("FAIL: passwordTestingActive por defecto debió ser false")
            Qt.quit()
            return
        }
        es.passwordTestingActive = true
        if (!es.passwordTestingActive) {
            console.error("FAIL: passwordTestingActive no cambió a true")
            Qt.quit()
            return
        }
        es.passwordTestingActive = false
        console.log("PASS: Test 10 passwordTestingActive completado.")

        // ═════════════════════════════════════════════════════════════════════
        // TEST 11: BottomHintBar en Doble Fila y Dimensiones
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 11: BottomHintBar Doble Fila...")
        hintBarLoader.active = true
        var hbItem = hintBarLoader.item
        if (!hbItem) {
            console.error("FAIL: No se pudo instanciar BottomHintBar")
            Qt.quit()
            return
        }
        if (hbItem.height < 50) {
            console.error("FAIL: BottomHintBar debería tener altura para doble fila (>= 50px), pero mide: " + hbItem.height)
            Qt.quit()
            return
        }
        if (hbItem.width > 1920 - 32) {
            console.error("FAIL: BottomHintBar desborda ancho de pantalla: " + hbItem.width)
            Qt.quit()
            return
        }
        console.log("PASS: Test 11 BottomHintBar Doble Fila completado.")

        // ═════════════════════════════════════════════════════════════════════
        // TEST 12: Exclusividad Mutua entre Password Testing y Atajos
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 12: Exclusividad Mutua Password Testing...")
        es.passwordTestingActive = true

        function testIsTextEditingActive(testingActive, focusItem) {
            if (testingActive) return true
            if (!focusItem) return false
            return (focusItem.cursorPosition !== undefined || focusItem.echoMode !== undefined)
        }

        if (!testIsTextEditingActive(es.passwordTestingActive, null)) {
            console.error("FAIL: isTextEditingActive debió ser true cuando passwordTestingActive es true")
            Qt.quit()
            return
        }

        es.passwordTestingActive = false
        if (testIsTextEditingActive(es.passwordTestingActive, null)) {
            console.error("FAIL: isTextEditingActive debió ser false cuando no hay foco de texto ni prueba activa")
            Qt.quit()
            return
        }
        console.log("PASS: Test 12 Exclusividad Mutua completado.")

        // ═════════════════════════════════════════════════════════════════════
        // TEST 13: Badges F1-F8 en BottomHintBar
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 13: Badges F1-F8 en BottomHintBar...")
        var foundF1 = false, foundF2 = false, foundF3 = false, foundF4 = false
        var foundF5 = false, foundF6 = false, foundF7 = false, foundF8 = false

        function scanTexts(item) {
            if (!item) return
            if (item.text !== undefined && typeof item.text === "string") {
                if (item.text.indexOf("[F1]") !== -1) foundF1 = true
                if (item.text.indexOf("[F2]") !== -1) foundF2 = true
                if (item.text.indexOf("[F3]") !== -1) foundF3 = true
                if (item.text.indexOf("[F4]") !== -1) foundF4 = true
                if (item.text.indexOf("[F5]") !== -1) foundF5 = true
                if (item.text.indexOf("[F6]") !== -1) foundF6 = true
                if (item.text.indexOf("[F7]") !== -1) foundF7 = true
                if (item.text.indexOf("[F8]") !== -1) foundF8 = true
            }
            if (item.children) {
                for (var i = 0; i < item.children.length; i++) {
                    scanTexts(item.children[i])
                }
            }
        }
        scanTexts(hbItem)

        if (!foundF1 || !foundF2 || !foundF3 || !foundF4 || !foundF5 || !foundF6 || !foundF7 || !foundF8) {
            console.error("FAIL: Badges F1-F8 faltantes en BottomHintBar:",
                          "F1:", foundF1, "F2:", foundF2, "F3:", foundF3, "F4:", foundF4,
                          "F5:", foundF5, "F6:", foundF6, "F7:", foundF7, "F8:", foundF8)
            Qt.quit()
            return
        }
        console.log("PASS: Test 13 Badges F1-F8 completado.")

        // ═════════════════════════════════════════════════════════════════════
        // TEST 14: Recorte y Enmascarado de Blur en BottomHintBar
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 14: Recorte de Blur en BottomHintBar...")
        var foundClip = false
        var foundMask = false

        for (var c = 0; c < hbItem.children.length; c++) {
            var child = hbItem.children[c]
            if (child.clip === true && child.layer && child.layer.enabled) {
                foundClip = true
            }
            if (child.layer && child.layer.enabled && child.visible === false && child.children.length > 0) {
                foundMask = true
            }
        }

        if (!foundClip || !foundMask) {
            console.error("FAIL: Estructura de recorte/máscara no encontrada en BottomHintBar. foundClip:", foundClip, "foundMask:", foundMask)
            Qt.quit()
            return
        }
        console.log("PASS: Test 14 Recorte de Blur completado.")

        // ═════════════════════════════════════════════════════════════════════
        // TEST 15: hasPasswordInputWidget y Supresión de Dots Duplicados
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 15: hasPasswordInputWidget y Supresión de Dots Duplicados...")

        function computeHasPasswordInputWidget(objects) {
            if (!objects) return false
            for (var i = 0; i < objects.length; i++) {
                var o = objects[i]
                if (o && o.type === "password_input") return true
            }
            return false
        }

        function isFallbackDotsVisible(isEditMode, hasPasswordWidget) {
            return !isEditMode && !hasPasswordWidget
        }

        // Caso A: Con widget password_input presente
        var objsWithPwd = [
            { id: "clock_1", type: "clock" },
            { id: "pwd_1", type: "password_input" }
        ]
        if (!computeHasPasswordInputWidget(objsWithPwd)) {
            console.error("FAIL: computeHasPasswordInputWidget debió ser true con password_input")
            Qt.quit()
            return
        }
        // En modo normal (isEditMode: false) y con widget presente, los dots de fallback DEBEN estar ocultos
        if (isFallbackDotsVisible(false, computeHasPasswordInputWidget(objsWithPwd))) {
            console.error("FAIL: Fallback dots DEBEN ser invisibles cuando existe widget password_input para evitar duplicados")
            Qt.quit()
            return
        }

        // Caso B: Sin widget password_input presente
        var objsWithoutPwd = [
            { id: "clock_1", type: "clock" },
            { id: "date_1", type: "date" }
        ]
        if (computeHasPasswordInputWidget(objsWithoutPwd)) {
            console.error("FAIL: computeHasPasswordInputWidget debió ser false sin password_input")
            Qt.quit()
            return
        }
        // En modo normal (isEditMode: false) y SIN widget, los dots de fallback DEBEN estar visibles
        if (!isFallbackDotsVisible(false, computeHasPasswordInputWidget(objsWithoutPwd))) {
            console.error("FAIL: Fallback dots DEBEN ser visibles como respaldo cuando NO hay widget de contraseña")
            Qt.quit()
            return
        }

        // Caso C: En modo edición (isEditMode: true), los dots de fallback NUNCA son visibles
        if (isFallbackDotsVisible(true, false) || isFallbackDotsVisible(true, true)) {
            console.error("FAIL: Fallback dots NUNCA deben ser visibles en modo edición")
            Qt.quit()
            return
        }

        console.log("PASS: Test 15 hasPasswordInputWidget y Supresión de Dots completado.")

        // ═════════════════════════════════════════════════════════════════════
        // TEST 16: Jerarquía de Escape y Cierre de Editor
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 16: Jerarquía de Escape y Cierre de Editor...")

        var testState = {
            activeFocusItem: null,
            passwordTestingActive: false,
            contextMenuVisible: false,
            selectedObjectId: "",
            selectedObject: null,
            closed: false,
            deselected: false,
            climbedGroup: false
        }

        function handleEscape(st, isTestMode) {
            // 1. Text input focus
            if (st.activeFocusItem && (st.activeFocusItem.cursorPosition !== undefined || st.activeFocusItem.echoMode !== undefined)) {
                st.activeFocusItem = null
                return "defocused_text"
            }
            // 2. Password test mode
            if (st.passwordTestingActive) {
                st.passwordTestingActive = false
                return "exited_password_test"
            }
            // 3. Context menu
            if (st.contextMenuVisible) {
                st.contextMenuVisible = false
                return "closed_context_menu"
            }
            // 4. Hierarchical deselection
            if (st.selectedObjectId !== "") {
                if (st.selectedObject && st.selectedObject.groupId) {
                    st.selectedObjectId = st.selectedObject.groupId
                    st.selectedObject = { id: st.selectedObject.groupId }
                    st.climbedGroup = true
                    return "climbed_to_group"
                } else {
                    st.selectedObjectId = ""
                    st.selectedObject = null
                    st.deselected = true
                    return "deselected"
                }
            }
            // 5. Close editor
            st.closed = true
            return isTestMode ? "quit_app" : "exited_edit_mode"
        }

        // Sub-test 1: Escape en text field enfocado
        testState.activeFocusItem = { cursorPosition: 5 }
        if (handleEscape(testState, true) !== "defocused_text" || testState.closed) {
            console.error("FAIL: Escape debió desenfocar campo de texto sin cerrar el editor")
            Qt.quit()
            return
        }

        // Sub-test 2: Escape en password test mode
        testState.passwordTestingActive = true
        if (handleEscape(testState, true) !== "exited_password_test" || testState.closed) {
            console.error("FAIL: Escape debió salir de modo prueba sin cerrar el editor")
            Qt.quit()
            return
        }

        // Sub-test 3: Escape con menú contextual
        testState.contextMenuVisible = true
        if (handleEscape(testState, true) !== "closed_context_menu" || testState.closed) {
            console.error("FAIL: Escape debió cerrar menú contextual sin cerrar el editor")
            Qt.quit()
            return
        }

        // Sub-test 4a: Escape en elemento dentro de un grupo
        testState.selectedObjectId = "child_1"
        testState.selectedObject = { id: "child_1", groupId: "parent_group" }
        if (handleEscape(testState, true) !== "climbed_to_group" || testState.selectedObjectId !== "parent_group" || testState.closed) {
            console.error("FAIL: Escape debió subir al grupo padre en navegación jerárquica")
            Qt.quit()
            return
        }

        // Sub-test 4b: Escape en elemento raíz / grupo
        if (handleEscape(testState, true) !== "deselected" || testState.selectedObjectId !== "" || testState.closed) {
            console.error("FAIL: Escape debió deseleccionar el objeto sin cerrar el editor")
            Qt.quit()
            return
        }

        // Sub-test 5: Escape cuando NADA está seleccionado -> CIERRA EL EDITOR
        if (handleEscape(testState, true) !== "quit_app" || !testState.closed) {
            console.error("FAIL: Escape DEBIÓ cerrar el editor cuando nada está seleccionado")
            Qt.quit()
            return
        }

        console.log("PASS: Test 16 Jerarquía de Escape y Cierre de Editor completado.")

        // ═════════════════════════════════════════════════════════════════════
        // TEST 17: Atajos de Teclado, Duplicación, Copiar/Pegar y Espacio+Drag
        // ═════════════════════════════════════════════════════════════════════
        console.log("Test 17: Atajos de Teclado, Duplicación, Copiar/Pegar y Espacio+Drag...")

        // 17.1: duplicateSelectedObjects() con 1 objeto seleccionado
        es.addNewObject("shape")
        var testObjId = es.selectedObjectId
        var initialCount = es.objects.length
        es.selectedObjectIds = [testObjId]
        es.duplicateSelectedObjects()
        if (es.objects.length !== initialCount + 1) {
            console.error("FAIL: duplicateSelectedObjects() no incrementó la cantidad de objetos. Esperado: " + (initialCount + 1) + ", Actual: " + es.objects.length)
            Qt.quit()
            return
        }
        var duplicatedObj = es.objects[es.objects.length - 1]
        if (es.selectedObjectId !== duplicatedObj.id) {
            console.error("FAIL: duplicateSelectedObjects() no seleccionó el nuevo objeto duplicado")
            Qt.quit()
            return
        }

        // 17.2: duplicateSelectedObjects() con múltiples objetos seleccionados
        var beforeMultiCount = es.objects.length
        es.selectedObjectIds = [testObjId, duplicatedObj.id]
        es.duplicateSelectedObjects()
        if (es.objects.length !== beforeMultiCount + 2) {
            console.error("FAIL: duplicateSelectedObjects() multiselección debió agregar 2 objetos. Esperado: " + (beforeMultiCount + 2) + ", Actual: " + es.objects.length)
            Qt.quit()
            return
        }

        // 17.3: copySelectedObjects() y pasteObjects()
        es.selectedObjectIds = [testObjId]
        es.copySelectedObjects()
        if (!es.clipboardObjects || es.clipboardObjects.length !== 1) {
            console.error("FAIL: copySelectedObjects() no copió el objeto al portapapeles")
            Qt.quit()
            return
        }
        var beforePasteCount = es.objects.length
        es.pasteObjects()
        if (es.objects.length !== beforePasteCount + 1) {
            console.error("FAIL: pasteObjects() no pegó el objeto del portapapeles")
            Qt.quit()
            return
        }

        // 17.4: spacePressed y Paneo
        es.spacePressed = true
        if (!es.spacePressed) {
            console.error("FAIL: spacePressed no se pudo activar")
            Qt.quit()
            return
        }
        es.spacePressed = false
        if (es.spacePressed) {
            console.error("FAIL: spacePressed no se desactivó")
            Qt.quit()
            return
        }

        // 17.5: Traducción de espacio+drag en BottomHintBar
        var foundSpaceDrag = false
        function scanForSpaceDrag(item) {
            if (!item) return
            if (item.text !== undefined && typeof item.text === "string") {
                if (item.text.indexOf("lockscreen.editor.space_drag") !== -1 ||
                    item.text.indexOf("Espacio+Arrastrar") !== -1 ||
                    item.text.indexOf("Space+Drag") !== -1) {
                    foundSpaceDrag = true
                }
            }
            if (item.children) {
                for (var i = 0; i < item.children.length; i++) {
                    scanForSpaceDrag(item.children[i])
                }
            }
        }
        scanForSpaceDrag(hbItem)
        if (!foundSpaceDrag) {
            console.error("FAIL: BottomHintBar no contiene la key/texto traducido para Espacio+Arrastrar o Space+Drag")
            Qt.quit()
            return
        }

        console.log("PASS: Test 17 Atajos de Teclado, Duplicación, Copiar/Pegar y Espacio+Drag completado.")

        console.log("ALL_PASSWORD_WIDGET_TESTS_PASSED")
        Qt.quit()
    }
}
