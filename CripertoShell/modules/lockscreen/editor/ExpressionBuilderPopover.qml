import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0
import ".."
import "../widgets"
import "./controls"
import "../LockFunctions.js" as LockFunctions

Item {
    id: studioRoot

    required property var stateRef
    property Item anchorPanel: null
    property real screenWidth: 1920
    property real screenHeight: 1080

    readonly property bool isOpen: !!(stateRef && stateRef.fxBuilderOpen && stateRef.hudVisible)
    readonly property string propKey: stateRef ? (stateRef.fxBuilderPropertyKey || "") : ""
    readonly property string propLabel: stateRef ? (stateRef.fxBuilderLabel || propKey) : propKey
    readonly property string propKind: stateRef ? (stateRef.fxBuilderKind || "number") : "number"
    readonly property string targetObjId: stateRef ? (stateRef.selectedObjectId || "") : ""
    readonly property string scopeId: {
        if (!stateRef || !stateRef.selectedObject) return "@"
        return stateRef.selectedObject.groupId ? String(stateRef.selectedObject.groupId) : "@"
    }

    property string draftExpr: ""
    property int activeStudioTab: 0 // 0: Recetas, 1: Variables, 2: Funciones, 3: Física
    property string searchFilter: ""

    readonly property var validation: LockExpressionEngine.validateExpression(draftExpr, propKind)
    readonly property bool isDraftValid: draftExpr.trim() === "" || validation.valid

    readonly property string currentMotionType: {
        if (!stateRef || propKey === "" || typeof stateRef.getPropertyMotion !== "function") return "instant"
        var m = stateRef.getPropertyMotion(propKey)
        if (!m || typeof m !== "object") return "instant"
        return m.type || "spring"
    }
    readonly property var currentMotionObj: (stateRef && propKey !== "" && typeof stateRef.getPropertyMotion === "function") ? stateRef.getPropertyMotion(propKey) : null
    readonly property real curSpringK: (currentMotionObj && currentMotionObj.spring !== undefined) ? Number(currentMotionObj.spring) : 10.0
    readonly property real curSpringDamping: (currentMotionObj && currentMotionObj.damping !== undefined) ? Number(currentMotionObj.damping) : 0.65
    readonly property real curSpringMass: (currentMotionObj && currentMotionObj.mass !== undefined) ? Number(currentMotionObj.mass) : 1.0

    visible: isOpen
    z: 9600
    anchors.fill: parent

    function syncFromState() {
        if (!stateRef || propKey === "" || typeof stateRef.getPropertyExpression !== "function") {
            draftExpr = ""
            return
        }
        draftExpr = stateRef.getPropertyExpression(propKey) || ""
        searchFilter = ""
    }

    onIsOpenChanged: {
        if (isOpen) {
            syncFromState()
        }
    }
    Component.onCompleted: {
        if (isOpen) {
            syncFromState()
        }
    }
    onPropKeyChanged: {
        if (isOpen) {
            syncFromState()
        }
    }
    onTargetObjIdChanged: {
        if (isOpen) {
            syncFromState()
        }
    }

    function insertSnippet(snippet) {
        var s = String(snippet || "")
        if (s === "") return
        var cur = studioRoot.draftExpr.trim()
        if (studioRoot.propKind === "color") {
            studioRoot.draftExpr = s
        } else if (cur === "") {
            studioRoot.draftExpr = s
        } else if (s.startsWith("+") || s.startsWith("-") || s.startsWith("*")) {
            studioRoot.draftExpr = cur + " " + s
        } else if (s.indexOf("(") !== -1 && (s.startsWith("sin") || s.startsWith("cos") || s.startsWith("when") || s.startsWith("morph") || s.startsWith("once") || s.startsWith("pulse"))) {
            studioRoot.draftExpr = s
        } else {
            studioRoot.draftExpr = cur + " + " + s
        }
    }

    function insertVariable(varName) {
        var cur = studioRoot.draftExpr
        if (cur.trim() === "") {
            studioRoot.draftExpr = varName
        } else if (cur.endsWith("(") || cur.endsWith(",") || cur.endsWith(" ") || cur.endsWith("?") || cur.endsWith(":")) {
            studioRoot.draftExpr = cur + varName
        } else {
            studioRoot.draftExpr = cur + " + " + varName
        }
    }

    function applyDraft() {
        if (!studioRoot.stateRef || studioRoot.propKey === "") return
        if (!studioRoot.isDraftValid) return
        var clean = studioRoot.draftExpr.trim()
        studioRoot.stateRef.setPropertyExpression(studioRoot.propKey, clean)
        if (clean !== "" && studioRoot.stateRef.notify) {
            studioRoot.stateRef.notify(I18n.t("lockscreen.editor.fx_applied", "Expresión aplicada a ") + studioRoot.propLabel, "info")
        }
        studioRoot.stateRef.closeFxBuilder()
    }

    // Drivers de vista previa en tiempo real
    LockPropertyDriverImpl {
        id: numPreviewDriver
        propName: studioRoot.propKey
        baseValue: 0
        expression: (studioRoot.isOpen && studioRoot.propKind === "number" && studioRoot.isDraftValid) ? studioRoot.draftExpr : ""
        scopeId: studioRoot.scopeId
        objId: studioRoot.targetObjId + "__fx_preview"
        motionConfig: studioRoot.currentMotionObj
    }

    LockColorPropertyDriver {
        id: colPreviewDriver
        propName: studioRoot.propKey
        baseColor: Theme.accent
        expression: (studioRoot.isOpen && studioRoot.propKind === "color" && studioRoot.isDraftValid) ? studioRoot.draftExpr : ""
        scopeId: studioRoot.scopeId
        objId: studioRoot.targetObjId + "__fx_preview"
    }

    readonly property var studioVariables: {
        var _t = (typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.contextRevision : 0
        var list = [
            { name: "isPlaying",      val: String(LockEnv.isAudioPlaying),       desc: "Multimedia reproduciéndose (0/1)" },
            { name: "hasMedia",       val: String(LockEnv.hasMedia),             desc: "Existe reproductor MPRIS activo" },
            { name: "hasCover",       val: String(LockEnv.hasCover),             desc: "Canción tiene carátula" },
            { name: "mediaProgress",  val: LockEnv.mediaProgress.toFixed(2),     desc: "Progreso canción (0.0 - 1.0)" },
            { name: "mediaPosition",  val: Math.round(LockEnv.mediaPosition) + "s", desc: "Segundos transcurridos audio" },
            { name: "mediaLength",    val: Math.round(LockEnv.mediaLength) + "s", desc: "Duración total audio" },
            { name: "battery",        val: Math.round(LockEnv.batteryPercentage) + "%", desc: "Nivel batería (0 - 100)" },
            { name: "isCharging",     val: String(LockEnv.isCharging),           desc: "Cargador conectado" },
            { name: "volume",         val: Math.round(LockEnv.masterVolume) + "%", desc: "Volumen maestro (0 - 100)" },
            { name: "isHovered",      val: "0/1",                                desc: "Cursor encima del elemento" },
            { name: "isPressed",      val: "0/1",                                desc: "Botón presionado en hitbox" },
            { name: "isCapsLock",     val: String(LockEnv.capsLockActive),       desc: "Bloq Mayús activo" },
            { name: "isWrongPassword",val: String(LockEnv.isWrongPassword),      desc: "Error de autenticación activo" },
            { name: "time",           val: "seg",                                desc: "Tiempo continuo animado" },
            { name: "hour",           val: String(LockEnv.hour),                 desc: "Hora actual (0 - 23)" },
            { name: "minute",         val: String(LockEnv.minute),               desc: "Minuto actual (0 - 59)" },
            { name: "second",         val: String(LockEnv.second),               desc: "Segundo actual (0 - 59)" },
            { name: "isMuted",        val: String(LockEnv.isMuted),              desc: "Audio maestro silenciado (0/1)" },
            { name: "isRecording",    val: String(LockEnv.isRecording),          desc: "Grabación de pantalla activa (0/1)" },
            { name: "isMicActive",    val: String(LockEnv.isMicActive),          desc: "Micrófono en uso (0/1)" },
            { name: "notifCount",     val: String(LockEnv.notifCount),           desc: "Notificaciones sin leer" },
            { name: "isDnd",          val: String(LockEnv.isDnd),                desc: "Modo No Molestar activo (0/1)" },
            { name: "isNight",        val: String(LockEnv.isNight),              desc: "Noche / fase lunar (0/1)" },
            { name: "dayProgress",    val: LockEnv.dayProgress.toFixed(2),       desc: "Progreso del día (0.0 - 1.0)" },
            { name: "weatherTemp",    val: Math.round(LockEnv.weatherTemp) + "°", desc: "Temperatura actual del clima" },
            { name: "passwordLength", val: String(LockEnv.passwordLength),       desc: "Longitud de contraseña actual" },
            { name: "isTypingPassword", val: String(LockEnv.isTypingPassword),   desc: "Escribiendo contraseña (0/1)" },
            { name: "authState",      val: LockEnv.authState,                    desc: "Estado Auth (idle|typing|checking|fail)" },
            { name: "cpuUsage",       val: Math.round(LockEnv.cpuUsage) + "%",   desc: "Uso de CPU en vivo (0 - 100)" },
            { name: "ramUsage",       val: Math.round(LockEnv.ramUsage) + "%",   desc: "Uso de RAM en vivo (0 - 100)" },
            { name: "pi",             val: "3.1416",                             desc: "Constante Pi" }
        ]
        // Variables locales de grupo / state
        if (studioRoot.stateRef && studioRoot.stateRef.selectedObject && studioRoot.stateRef.selectedObject.groupId) {
            var gObj = studioRoot.stateRef.getObjectById(studioRoot.stateRef.selectedObject.groupId)
            if (gObj && gObj.state) {
                var keys = Object.keys(gObj.state)
                for (var i = 0; i < keys.length; i++) {
                    var k = keys[i]
                    list.unshift({
                        name: k,
                        val: String(LockStateStore.get(k, studioRoot.scopeId)),
                        desc: "Estado local del grupo"
                    })
                }
            }
        }
        return list
    }

    readonly property var studioRecipes: studioRoot.propKind === "color"
        ? [
            { title: "Activo vs Apagado", expr: "isPlaying ? accent : muted", desc: "Acento al reproducir música" },
            { title: "Morfeo Suave en Hover", expr: "morph(isHovered, text, accent, 180)", desc: "Interpola color al pasar cursor" },
            { title: "Alerta Batería Baja", expr: "battery < 20 ? #ef4444 : accent", desc: "Rojo por debajo del 20%" },
            { title: "Batería Gradual", expr: "mix(#ef4444, accent, clamp(battery / 100, 0, 1))", desc: "Mezcla continua por carga" },
            { title: "Acento de Portada", expr: "isPlaying ? mediaAccent : alpha(text, 0.55)", desc: "Color dominante del álbum activo" },
            { title: "Pulso Suave Acento", expr: "pulse(2200, accent, color3)", desc: "Latido armónico 2.2s" },
            { title: "Alerta Grabación", expr: "isRecording ? #ef4444 : alpha(muted, 0.35)", desc: "Indicador reactivo de captura" },
            { title: "Error de Contraseña", expr: "when(isWrongPassword, #ff5555, accent, 150)", desc: "Destello instantáneo en fallo" }
        ]
        : [
            { title: "Oscilación Armónica", expr: "sin(time * 2) * 12", desc: "Flotación sinusoidal continua" },
            { title: "Respiración en Reproducción", expr: "isPlaying ? (1.0 + sin(time * 3) * 0.05) : 1.0", desc: "Pulso sutil solo con audio" },
            { title: "Barra Progreso Audio", expr: "mediaProgress * 304", desc: "Ancho dinámico por canción" },
            { title: "Barra CPU Suavizada", expr: "remapClamp(cpuUsage, 0, 100, 8, 220)", desc: "Ancho continuo según uso de CPU" },
            { title: "Onda Triangular Lenta", expr: "triangle(time, 4.0, 0.45, 1.0)", desc: "Brillo u opacidad lineal periódica" },
            { title: "Escala Hover Smooth", expr: "morph(isHovered, 1.0, 1.08, 160, OutBack)", desc: "Zoom suave al pasar cursor" },
            { title: "Entrada Única (Intro)", expr: "once(0.4, 1.0, 260, 0, OutBack)", desc: "Animación al aparecer lockscreen" },
            { title: "Manecilla Segundero", expr: "second * 6", desc: "Ángulo real del reloj analógico" },
            { title: "Condicional con Audio", expr: "when(isPlaying, 1.0, 0.35, 200)", desc: "Opacidad o factor reactivo" }
        ]

    readonly property var catalogFunctions: {
        var raw = LockFunctions.getCatalogList()
        var q = studioRoot.searchFilter.trim().toLowerCase()
        if (q === "") return raw
        return raw.filter(function(f) {
            return f.name.toLowerCase().indexOf(q) !== -1
                || (f.desc || "").toLowerCase().indexOf(q) !== -1
                || (f.category || "").toLowerCase().indexOf(q) !== -1
        })
    }

    // Backdrop ligero para cerrar si se pulsa fuera del Studio
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: if (studioRoot.stateRef) studioRoot.stateRef.closeFxBuilder()
    }

    Rectangle {
        id: studioCard
        width: Math.min(370, Math.max(290, studioRoot.screenWidth - 40))
        height: Math.min(540, Math.max(340, studioRoot.screenHeight - 120))
        x: studioRoot.anchorPanel
            ? Math.max(16, studioRoot.anchorPanel.x - width - 12)
            : Math.max(16, studioRoot.screenWidth - width - 340)
        y: studioRoot.anchorPanel
            ? Math.max(12, Math.min(studioRoot.screenHeight - height - 74, studioRoot.anchorPanel.y + 40))
            : 80
        radius: 14
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.05), 0.98)
        border.color: Theme.accent
        border.width: 1

        layer.enabled: studioRoot.visible && !GamemodeService.gamemodeActive
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#a0000000"
            shadowBlur: 0.75
            shadowVerticalOffset: 8
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => mouse.accepted = true
        }

        ColumnLayout {
            anchors { fill: parent; margins: 12 }
            spacing: 8

            // Header
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    height: 20
                    implicitWidth: fxTag.implicitWidth + 10
                    radius: 5
                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                    border.color: Theme.accent
                    border.width: 1
                    Text {
                        id: fxTag
                        anchors.centerIn: parent
                        text: "fx"
                        color: Theme.accent
                        font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Text {
                        text: "Studio [fx] · " + studioRoot.propLabel
                        color: Theme.text
                        font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    Text {
                        text: "Propiedad: " + studioRoot.propKey + " (" + (studioRoot.propKind === "color" ? "Color" : "Numérica") + ")"
                        color: Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 9 }
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                // Vista previa en vivo
                Rectangle {
                    visible: studioRoot.draftExpr.trim() !== "" && studioRoot.isDraftValid
                    height: 22
                    implicitWidth: studioRoot.propKind === "color" ? 56 : (liveValTxt.implicitWidth + 14)
                    radius: 6
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.05, 0.90)
                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                    border.width: 1

                    Row {
                        anchors.centerIn: parent
                        spacing: 4
                        Rectangle {
                            visible: studioRoot.propKind === "color"
                            width: 12; height: 12; radius: 3
                            anchors.verticalCenter: parent.verticalCenter
                            color: colPreviewDriver.value
                            border.color: Qt.rgba(1, 1, 1, 0.25)
                            border.width: 1
                        }
                        Text {
                            id: liveValTxt
                            anchors.verticalCenter: parent.verticalCenter
                            text: studioRoot.propKind === "color"
                                ? String(colPreviewDriver.value)
                                : ("= " + (Math.round(numPreviewDriver.value * 100) / 100))
                            color: Theme.accent
                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                        }
                    }
                }

                Rectangle {
                    width: 22; height: 22; radius: 6
                    color: studioCloseHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14) : "transparent"
                    HoverHandler { id: studioCloseHov }
                    Image {
                        anchors.centerIn: parent
                        width: 11; height: 11
                        source: Theme.iconsPath + "close.svg"
                        sourceSize: Qt.size(11, 11)
                        layer.enabled: studioRoot.visible && !GamemodeService.gamemodeActive
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (studioRoot.stateRef) studioRoot.stateRef.closeFxBuilder()
                    }
                }
            }

            // Caja de edición directa + validación AST
            Rectangle {
                Layout.fillWidth: true
                height: 36
                radius: 8
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.max(0, Theme.surface.hsvValue - 0.05), 0.95)
                border.color: !studioRoot.isDraftValid
                    ? Theme.danger
                    : (exprField.activeFocus ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.16))
                border.width: (!studioRoot.isDraftValid || exprField.activeFocus) ? 1.5 : 1

                TextInput {
                    id: exprField
                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                    selectByMouse: true
                    clip: true
                    text: studioRoot.draftExpr
                    CustomTextCursor {}

                    onTextEdited: {
                        if (studioRoot.draftExpr !== text) studioRoot.draftExpr = text
                    }
                    onAccepted: studioRoot.applyDraft()
                    Keys.onEscapePressed: if (studioRoot.stateRef) studioRoot.stateRef.closeFxBuilder()

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: studioRoot.propKind === "color" ? "Ej: isPlaying ? accent : muted" : "Ej: sin(time * 2) * 10"
                        color: Theme.muted
                        opacity: 0.55
                        font: exprField.font
                        visible: exprField.text === "" && !exprField.activeFocus
                    }
                }
            }

            // Error AST inline si es inválido
            Rectangle {
                visible: !studioRoot.isDraftValid && studioRoot.draftExpr.trim() !== ""
                Layout.fillWidth: true
                implicitHeight: errTxt.implicitHeight + 8
                radius: 6
                color: Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.14)
                border.color: Theme.danger
                border.width: 1

                Text {
                    id: errTxt
                    anchors { fill: parent; margins: 6 }
                    text: studioRoot.validation.error || "Expresión inválida"
                    color: Theme.danger
                    font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                    wrapMode: Text.WordWrap
                }
            }

            // Selector interno del Studio
            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: [
                        { id: 0, label: "Recetas" },
                        { id: 1, label: "Variables" },
                        { id: 2, label: "Funciones" },
                        { id: 3, label: "Física" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool isCur: studioRoot.activeStudioTab === modelData.id
                        Layout.fillWidth: true
                        height: 25
                        radius: 6
                        color: isCur
                            ? Theme.accent
                            : (stTabHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04))
                        border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                        border.width: 1
                        HoverHandler { id: stTabHov }

                        Text {
                            anchors.centerIn: parent
                            text: modelData.label
                            color: isCur ? Theme.surface : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 10; bold: isCur }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                studioRoot.activeStudioTab = modelData.id
                                studioRoot.searchFilter = ""
                            }
                        }
                    }
                }
            }

            // Buscador para Variables y Funciones
            Rule9TextInput {
                visible: studioRoot.activeStudioTab === 1 || studioRoot.activeStudioTab === 2
                text: studioRoot.searchFilter
                placeholder: studioRoot.activeStudioTab === 1 ? "Filtrar variables…" : "Filtrar funciones…"
                showClearBtn: true
                onTextModified: t => studioRoot.searchFilter = t
            }

            // Contenido deslizable del Studio
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Flickable {
                    id: studioFlick
                    anchors.fill: parent
                    contentWidth: width - studioVbar.reservedSpace
                    contentHeight: studioBodyCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    CustomScrollBar {
                        id: studioVbar
                        flickable: studioFlick
                    }

                    ColumnLayout {
                        id: studioBodyCol
                        width: studioFlick.contentWidth
                        spacing: 6

                        // TAB 0: RECETAS (1 CLIC)
                        Repeater {
                            model: studioRoot.activeStudioTab === 0 ? studioRoot.studioRecipes : []
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: recCol.implicitHeight + 12
                                radius: 8
                                color: recHov.hovered
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                                border.color: recHov.hovered
                                    ? Theme.accent
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.09)
                                border.width: 1
                                HoverHandler { id: recHov }

                                ColumnLayout {
                                    id: recCol
                                    anchors { top: parent.top; left: parent.left; right: parent.right; margins: 8 }
                                    spacing: 2

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text {
                                            text: modelData.title
                                            color: Theme.text
                                            font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                                            Layout.fillWidth: true
                                        }
                                        Text {
                                            text: "Usar"
                                            color: Theme.accent
                                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                            visible: recHov.hovered
                                        }
                                    }
                                    Text {
                                        text: modelData.expr
                                        color: Theme.accent
                                        font { family: Theme.fontFamily; pixelSize: 10 }
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                    Text {
                                        text: modelData.desc
                                        color: Theme.muted
                                        font { family: Theme.fontFamily; pixelSize: 9 }
                                        Layout.fillWidth: true
                                        wrapMode: Text.WordWrap
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: studioRoot.insertSnippet(modelData.expr)
                                }
                            }
                        }

                        // TAB 1: VARIABLES CON VALOR EN VIVO
                        Repeater {
                            model: {
                                if (studioRoot.activeStudioTab !== 1) return []
                                var q = studioRoot.searchFilter.trim().toLowerCase()
                                if (q === "") return studioRoot.studioVariables
                                return studioRoot.studioVariables.filter(function(v) {
                                    return v.name.toLowerCase().indexOf(q) !== -1 || v.desc.toLowerCase().indexOf(q) !== -1
                                })
                            }
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: varRow.implicitHeight + 10
                                radius: 7
                                color: varHov.hovered
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                                border.color: varHov.hovered
                                    ? Theme.accent
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                border.width: 1
                                HoverHandler { id: varHov }

                                RowLayout {
                                    id: varRow
                                    anchors { fill: parent; margins: 7 }
                                    spacing: 6

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Text {
                                            text: modelData.name
                                            color: Theme.accent
                                            font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                                        }
                                        Text {
                                            text: modelData.desc
                                            color: Theme.muted
                                            font { family: Theme.fontFamily; pixelSize: 9 }
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }
                                    }

                                    Rectangle {
                                        height: 18
                                        implicitWidth: liveChipTxt.implicitWidth + 10
                                        radius: 4
                                        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.06, 0.85)
                                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14)
                                        border.width: 1
                                        Text {
                                            id: liveChipTxt
                                            anchors.centerIn: parent
                                            text: modelData.val
                                            color: Theme.text
                                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                        }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: studioRoot.insertVariable(modelData.name)
                                }
                            }
                        }

                        // TAB 2: CATALOGO DINAMICO DE FUNCIONES
                        Repeater {
                            model: studioRoot.activeStudioTab === 2 ? studioRoot.catalogFunctions : []
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: fnCol.implicitHeight + 12
                                radius: 8
                                color: fnHov.hovered
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                                border.color: fnHov.hovered
                                    ? Theme.accent
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                border.width: 1
                                HoverHandler { id: fnHov }

                                ColumnLayout {
                                    id: fnCol
                                    anchors { top: parent.top; left: parent.left; right: parent.right; margins: 8 }
                                    spacing: 2

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text {
                                            text: modelData.signature || modelData.name
                                            color: Theme.accent
                                            font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            text: modelData.category || ""
                                            color: Theme.muted
                                            font { family: Theme.fontFamily; pixelSize: 8 }
                                        }
                                    }

                                    Text {
                                        visible: (modelData.desc || "") !== ""
                                        text: modelData.desc || ""
                                        color: Theme.muted
                                        font { family: Theme.fontFamily; pixelSize: 9 }
                                        wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: studioRoot.insertSnippet(modelData.snippet || (modelData.name + "()"))
                                }
                            }
                        }

                        // TAB 3: FISICA / SPRING INLINE
                        ColumnLayout {
                            visible: studioRoot.activeStudioTab === 3
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: "Suaviza los saltos cuando la fórmula cambia de valor (como en condicionales, música o hover)."
                                color: Theme.muted
                                font { family: Theme.fontFamily; pixelSize: 9 }
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 6

                                readonly property var motionPresets: [
                                    { label: "Directo (Sin Resorte)", mode: "instant", k: 0, d: 0, m: 1 },
                                    { label: "Spring Suave", mode: "spring", k: 7.5, d: 0.92, m: 0.5 },
                                    { label: "Spring Reactivo", mode: "spring", k: 12.0, d: 0.85, m: 0.8 },
                                    { label: "Spring Rebote", mode: "spring", k: 16.0, d: 0.50, m: 1.0 }
                                ]

                                Repeater {
                                    model: parent.motionPresets
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool isSel: modelData.mode === "instant"
                                            ? studioRoot.currentMotionType === "instant"
                                            : (studioRoot.currentMotionType === "spring"
                                               && Math.abs(studioRoot.curSpringK - modelData.k) < 0.2
                                               && Math.abs(studioRoot.curSpringDamping - modelData.d) < 0.03)
                                        height: 24
                                        implicitWidth: mpTxt.implicitWidth + 14
                                        radius: 6
                                        color: isSel ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                                        border.color: isSel ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                                        border.width: 1
                                        Text {
                                            id: mpTxt
                                            anchors.centerIn: parent
                                            text: modelData.label
                                            color: isSel ? Theme.accent : Theme.text
                                            font { family: Theme.fontFamily; pixelSize: 9; bold: isSel }
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (!studioRoot.stateRef || studioRoot.propKey === "") return
                                                if (modelData.mode === "instant") {
                                                    studioRoot.stateRef.setPropertyMotion(studioRoot.propKey, null)
                                                } else {
                                                    studioRoot.stateRef.setPropertyMotion(studioRoot.propKey, {
                                                        type: "spring",
                                                        spring: modelData.k,
                                                        damping: modelData.d,
                                                        mass: modelData.m,
                                                        epsilon: LockExpressionEngine.getDefaultEpsilon(studioRoot.propKey)
                                                    })
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            ColumnLayout {
                                visible: studioRoot.currentMotionType === "spring"
                                Layout.fillWidth: true
                                spacing: 6

                                KitchenSinkSlider {
                                    label: "Rigidez (Stiffness)"
                                    value: studioRoot.curSpringK
                                    from: 2.0; to: 30.0; stepSize: 0.5; decimals: 1
                                    onValueModified: val => {
                                        if (studioRoot.stateRef && studioRoot.propKey !== "") {
                                            studioRoot.stateRef.setPropertyMotion(studioRoot.propKey, {
                                                type: "spring",
                                                spring: val,
                                                damping: studioRoot.curSpringDamping,
                                                mass: studioRoot.curSpringMass,
                                                epsilon: LockExpressionEngine.getDefaultEpsilon(studioRoot.propKey)
                                            })
                                        }
                                    }
                                }
                                KitchenSinkSlider {
                                    label: "Amortiguación (Damping)"
                                    value: studioRoot.curSpringDamping
                                    from: 0.2; to: 1.5; stepSize: 0.02; decimals: 2
                                    onValueModified: val => {
                                        if (studioRoot.stateRef && studioRoot.propKey !== "") {
                                            studioRoot.stateRef.setPropertyMotion(studioRoot.propKey, {
                                                type: "spring",
                                                spring: studioRoot.curSpringK,
                                                damping: val,
                                                mass: studioRoot.curSpringMass,
                                                epsilon: LockExpressionEngine.getDefaultEpsilon(studioRoot.propKey)
                                            })
                                        }
                                    }
                                }
                                KitchenSinkSlider {
                                    label: "Masa (Inercia)"
                                    value: studioRoot.curSpringMass
                                    from: 0.2; to: 2.5; stepSize: 0.05; decimals: 2
                                    onValueModified: val => {
                                        if (studioRoot.stateRef && studioRoot.propKey !== "") {
                                            studioRoot.stateRef.setPropertyMotion(studioRoot.propKey, {
                                                type: "spring",
                                                spring: studioRoot.curSpringK,
                                                damping: studioRoot.curSpringDamping,
                                                mass: val,
                                                epsilon: LockExpressionEngine.getDefaultEpsilon(studioRoot.propKey)
                                            })
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Barra inferior de acciones
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    height: 30
                    implicitWidth: clrBtnTxt.implicitWidth + 18
                    radius: 7
                    color: clrHov.hovered ? Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.22) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                    border.color: clrHov.hovered ? Theme.danger : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: 1
                    HoverHandler { id: clrHov }
                    Text {
                        id: clrBtnTxt
                        anchors.centerIn: parent
                        text: I18n.t("lockscreen.editor.clear_expression", "Limpiar [fx]")
                        color: clrHov.hovered ? Theme.danger : Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            studioRoot.draftExpr = ""
                            if (studioRoot.stateRef && studioRoot.propKey !== "") {
                                studioRoot.stateRef.setPropertyExpression(studioRoot.propKey, "")
                                studioRoot.stateRef.setPropertyMotion(studioRoot.propKey, null)
                                studioRoot.stateRef.closeFxBuilder()
                            }
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    height: 30
                    implicitWidth: applyTxt.implicitWidth + 24
                    radius: 7
                    enabled: studioRoot.isDraftValid
                    opacity: studioRoot.isDraftValid ? 1.0 : 0.45
                    color: applyHov.hovered ? Qt.lighter(Theme.accent, 1.08) : Theme.accent
                    HoverHandler { id: applyHov; enabled: studioRoot.isDraftValid }

                    Text {
                        id: applyTxt
                        anchors.centerIn: parent
                        text: I18n.t("lockscreen.editor.apply", "Aplicar")
                        color: Theme.surface
                        font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: studioRoot.isDraftValid
                        cursorShape: studioRoot.isDraftValid ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                        onClicked: studioRoot.applyDraft()
                    }
                }
            }
        }
    }
}
