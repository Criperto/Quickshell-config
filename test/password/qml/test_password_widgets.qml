import QtQuick
import quickshell 1.0
import "file:///home/tomas/.config/quickshell/lockscreen_v2"
import "file:///home/tomas/.config/quickshell/lockscreen_v2/widgets"
import "file:///home/tomas/.config/quickshell/lockscreen_v2/editor"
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
        console.log("ALL_PASSWORD_WIDGET_TESTS_PASSED")
        Qt.quit()
    }
}
