import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0
import "../controls"
import "../.."

ColumnLayout {
    id: root

    required property var stateRef
    property string screenName: ""
    property string wallpaperPath: ""

    readonly property var selObj: root.stateRef ? root.stateRef.selectedObject : null
    readonly property string effectiveScreenName: screenName !== ""
        ? screenName
        : (selObj && selObj.targetScreen && selObj.targetScreen !== "all"
            ? selObj.targetScreen
            : (root.stateRef && root.stateRef.activeScreen ? root.stateRef.activeScreen.name : ""))

    readonly property string currentWallpaperPath: {
        if (wallpaperPath !== "") return wallpaperPath
        if (!root.stateRef) return ""
        if (root.stateRef.getWallpaperForScreen) {
            return root.stateRef.getWallpaperForScreen(root.effectiveScreenName)
        }
        if (root.stateRef.getWallpaperForActiveScreen) {
            return root.stateRef.getWallpaperForActiveScreen()
        }
        return ""
    }

    readonly property string curModel: {
        if (typeof WallpaperMaskService !== "undefined" && currentWallpaperPath !== "") {
            var m = WallpaperMaskService.getEffectiveModelForWallpaper(currentWallpaperPath, (root.stateRef && root.stateRef.maskModelName) ? root.stateRef.maskModelName : "")
            if (m && m !== "") return m
        }
        if (selObj && selObj.screenModels && selObj.screenModels[effectiveScreenName]) {
            return selObj.screenModels[effectiveScreenName]
        }
        if (selObj && selObj.wallpaperModels && selObj.wallpaperModels[currentWallpaperPath]) {
            return selObj.wallpaperModels[currentWallpaperPath]
        }
        return (root.stateRef && root.stateRef.maskModelName) ? root.stateRef.maskModelName : "birefnet-general"
    }
    readonly property real curChoke: (root.stateRef && root.stateRef.maskChoke !== undefined && root.stateRef.maskChoke !== null) ? root.stateRef.maskChoke : 1.5
    readonly property bool curInvert: root.stateRef ? root.stateRef.invertMask : false

    readonly property bool isGenerating: (typeof WallpaperMaskService !== "undefined") ? WallpaperMaskService.isGenerating : false
    readonly property string lastError: (typeof WallpaperMaskService !== "undefined") ? WallpaperMaskService.lastError : ""
    readonly property bool isWallpaperBlurred: (typeof LockscreenConfig !== "undefined" && LockscreenConfig.blurWallpaper)

    // Ruta reactiva pura de la máscara para este monitor específico
    readonly property string maskPath: {
        // 1. Primero la máscara del modelo seleccionado para este wallpaper
        if (typeof WallpaperMaskService !== "undefined" && currentWallpaperPath !== "") {
            var specM = WallpaperMaskService.getMaskPath(currentWallpaperPath, curModel, curInvert, curChoke)
            if (specM && specM !== "") return specM
        }
        // 2. Fallback a la máscara del monitor
        if (root.stateRef && root.stateRef.getMaskForScreen) {
            var m = root.stateRef.getMaskForScreen(root.effectiveScreenName)
            if (m && m !== "") return m
        }
        return ""
    }

    // Solicitud imperativa de verificación / generación para todos los monitores
    function triggerEnsure() {
        if (root.isWallpaperBlurred) return
        if (typeof WallpaperMaskService === "undefined") return

        var ensured = {}
        if (typeof Quickshell !== "undefined" && Quickshell.screens) {
            for (var i = 0; i < Quickshell.screens.length; i++) {
                var scr = Quickshell.screens[i]
                if (!scr || !scr.name) continue
                var wp = root.stateRef ? root.stateRef.getWallpaperForScreen(scr.name) : ""
                if (wp && wp !== "" && !ensured[wp]) {
                    ensured[wp] = true
                    var m = WallpaperMaskService.getEffectiveModelForWallpaper(wp, curModel)
                    WallpaperMaskService.ensureMask(wp, m, curInvert, curChoke, scr.name)
                }
            }
        }
        // Fallback
        var anyEnsured = false
        for (var k in ensured) { anyEnsured = true; break }
        if (!anyEnsured && currentWallpaperPath !== "") {
            var fm = WallpaperMaskService.getEffectiveModelForWallpaper(currentWallpaperPath, curModel)
            WallpaperMaskService.ensureMask(currentWallpaperPath, fm, curInvert, curChoke)
        }
    }

    Component.onCompleted: {
        triggerEnsure()
    }

    onCurModelChanged: {
        triggerEnsure()
    }

    onCurChokeChanged: {
        triggerEnsure()
    }

    onCurInvertChanged: {
        triggerEnsure()
    }

    onCurrentWallpaperPathChanged: {
        triggerEnsure()
    }

    Layout.fillWidth: true
    spacing: 12

    SectionDivider { label: "Recorte de Fondo (Depth Effect)" }

    Text {
        text: "Utiliza redes neuronales (rembg) para separar el fondo y los sujetos de tu fondo de pantalla, creando un efecto de profundidad tipo iPhone."
        color: Theme.muted
        font { family: Theme.fontFamily; pixelSize: 10 }
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }

    // Banner de advertencia cuando difuminar wallpapers está activo
    Rectangle {
        Layout.fillWidth: true
        visible: root.isWallpaperBlurred
        implicitHeight: blurBannerRow.implicitHeight + 16
        radius: 8
        color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.15)
        border.color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.40)
        border.width: 1

        RowLayout {
            id: blurBannerRow
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                margins: 8
            }
            spacing: 8

            Text {
                text: "⚠️"
                font.pixelSize: 14
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: I18n.t("lockscreen.editor.mask_disabled_by_blur", "El recorte de máscara está desactivado porque 'Difuminar wallpapers' está activo en la configuración.")
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: 11; bold: false }
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }
    }

    // 1. Estado de Inferencia y Previsualización de la Máscara
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: cardLayout.implicitHeight + 20
        radius: 10
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.03, 0.60)
        border.color: root.isWallpaperBlurred
            ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.40)
            : (root.isGenerating
                ? Theme.warning
                : (root.maskPath !== "" ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)))
        border.width: (root.isGenerating || root.isWallpaperBlurred) ? 1.5 : 1
        clip: true

        Behavior on implicitHeight {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
        }

        ColumnLayout {
            id: cardLayout
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                margins: 10
            }
            spacing: 8

            // Fila de estado principal
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    width: 12
                    height: 12
                    radius: 6
                    color: root.isWallpaperBlurred ? Theme.warning : (root.isGenerating ? Theme.warning : (root.maskPath !== "" ? Theme.accent : Theme.muted))

                    SequentialAnimation on opacity {
                        running: root.isGenerating
                        loops: Animation.Infinite
                        NumberAnimation { from: 1.0; to: 0.3; duration: 600; easing.type: Easing.InOutQuad }
                        NumberAnimation { from: 0.3; to: 1.0; duration: 600; easing.type: Easing.InOutQuad }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: root.isWallpaperBlurred
                            ? (I18n.t("config.lockscreen.blur_wallpaper", "Difuminar wallpapers") + " activo")
                            : (root.isGenerating
                                ? "Generando máscara con IA..."
                                : (root.maskPath !== ""
                                    ? "✓ Máscara lista en caché"
                                    : (root.lastError !== "" ? "❌ Error en generación" : "Máscara pendiente")))
                        color: root.isWallpaperBlurred ? Theme.warning : (root.isGenerating ? Theme.warning : (root.maskPath !== "" ? Theme.accent : (root.lastError !== "" ? Theme.danger : Theme.text)))
                        font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                    }

                    Text {
                        text: root.isWallpaperBlurred
                            ? "El recorte no tiene efecto con fondo difuminado"
                            : (root.isGenerating
                                ? ("Modelo: " + root.curModel + " • procesando en segundo plano...")
                                : (root.maskPath !== ""
                                    ? (root.curInvert ? "Fondo Invertido" : "Sujeto") + " • " + root.curModel
                                    : (root.lastError !== "" ? root.lastError : "Haz clic en Regenerar para procesar")))
                        color: Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 9 }
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                // Botón de Cancelar durante la generación
                Rectangle {
                    visible: root.isGenerating
                    width: cancelGenTxt.implicitWidth + 14
                    height: 24
                    radius: 6
                    color: cancelGenMa.containsMouse ? Theme.danger : Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.20)
                    border.color: Theme.danger
                    border.width: 1

                    Text {
                        id: cancelGenTxt
                        anchors.centerIn: parent
                        text: I18n.t("wallpaper.mask.cancel_button", "Cancelar")
                        color: cancelGenMa.containsMouse ? Theme.surface : Theme.danger
                        font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                    }

                    MouseArea {
                        id: cancelGenMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (typeof WallpaperMaskService !== "undefined") {
                                WallpaperMaskService.cancelGeneration()
                            }
                        }
                    }
                }

                // Botón de Forzar Regeneración
                Rectangle {
                    visible: !root.isGenerating
                    width: regenTxt.implicitWidth + 14
                    height: 24
                    radius: 6
                    color: regenMa.containsMouse ? Theme.accent : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                    border.color: Theme.accent
                    border.width: 1
                    enabled: !root.isGenerating && !root.isWallpaperBlurred
                    opacity: enabled ? 1.0 : 0.4

                    Text {
                        id: regenTxt
                        anchors.centerIn: parent
                        text: "Regenerar"
                        color: regenMa.containsMouse ? Theme.surface : Theme.accent
                        font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                    }

                    MouseArea {
                        id: regenMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.stateRef && root.stateRef.selectedObjectId) {
                                root.stateRef.regenerateWallpaperMask(root.stateRef.selectedObjectId)
                            }
                        }
                    }
                }
            }

            // Barra de progreso indeterminada durante generación
            Rectangle {
                visible: root.isGenerating
                Layout.fillWidth: true
                height: 4
                radius: 2
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                clip: true

                Rectangle {
                    id: progBar
                    height: parent.height
                    width: Math.round(parent.width * 0.35)
                    radius: 2
                    color: Theme.warning

                    SequentialAnimation on x {
                        running: root.isGenerating
                        loops: Animation.Infinite
                        NumberAnimation { from: -progBar.width; to: progBar.parent ? progBar.parent.width : 300; duration: 1200; easing.type: Easing.InOutQuad }
                    }
                }
            }

            // Vista previa en miniatura de la máscara para este monitor
            Rectangle {
                id: monThumbContainer
                visible: !root.isGenerating && root.maskPath !== ""
                Layout.fillWidth: true
                Layout.preferredHeight: 110
                radius: 8
                color: "#16161a"
                border.color: monThumbMa.containsMouse ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: monThumbMa.containsMouse ? 1.5 : 1
                clip: true

                Behavior on border.color {
                    ColorAnimation { duration: 150 }
                }

                // Patrón de tablero de ajedrez
                Canvas {
                    anchors.fill: parent
                    renderTarget: Canvas.FramebufferObject
                    onPaint: {
                        var ctx = getContext("2d")
                        var sz = 10
                        for (var x = 0; x < width; x += sz) {
                            for (var y = 0; y < height; y += sz) {
                                ctx.fillStyle = ((Math.floor(x / sz) + Math.floor(y / sz)) % 2 === 0) ? "#18181e" : "#22222a"
                                ctx.fillRect(x, y, sz, sz)
                            }
                        }
                    }
                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()
                }

                // Imagen de la máscara
                Image {
                    anchors.fill: parent
                    anchors.margins: 4
                    source: root.maskPath !== "" ? ("file://" + root.maskPath) : ""
                    sourceSize: Qt.size(Math.max(1, width), Math.max(1, height))
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    asynchronous: true
                    cache: false
                }

                // Overlay de hover
                Rectangle {
                    anchors.fill: parent
                    color: Qt.rgba(0, 0, 0, monThumbMa.containsMouse ? 0.35 : 0.0)
                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 150 }
                    }
                }

                // Píldora inferior con nombre de monitor
                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 22
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.90)

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 5

                        Text {
                            text: "🔍"
                            font.pixelSize: 10
                            opacity: monThumbMa.containsMouse ? 1.0 : 0.7
                        }

                        Text {
                            text: {
                                var label = root.effectiveScreenName !== ""
                                    ? ("Monitor: " + root.effectiveScreenName)
                                    : "Vista previa"
                                return monThumbMa.containsMouse
                                    ? "Clic para ampliar • " + label
                                    : label
                            }
                            color: monThumbMa.containsMouse ? Theme.accent : Theme.muted
                            font { family: Theme.fontFamily; pixelSize: 8; bold: true }
                        }
                    }
                }

                MouseArea {
                    id: monThumbMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.stateRef && root.maskPath !== "") {
                            var mLabel = (root.effectiveScreenName !== "" ? (root.effectiveScreenName + " • ") : "") +
                                ((root.curInvert ? "Fondo Invertido" : "Sujeto") + " • " + root.curModel)
                            root.stateRef.openMaskLightbox("file://" + root.maskPath, mLabel)
                        }
                    }
                }
            }
        }
    }

    // 2. Selector de Modelo de IA (Modelos de Alta Calidad)
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "Modelo de Inteligencia Artificial"
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
            }
            Item { Layout.fillWidth: true }
            Text {
                text: "Shift + Click: solo " + (root.effectiveScreenName || "este monitor")
                color: Theme.accent
                font { family: Theme.fontFamily; pixelSize: 8; bold: true }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: [
                    { id: "birefnet-general", label: "BiRefNet Ultra HD (Recomendado)", sub: "Bordes ultra finos y máxima resolución (~200 MB)" },
                    { id: "isnet-anime", label: "Anime / Ilustración (ISNet HD)", sub: "Excelente para dibujos y anime (~170 MB)" },
                    { id: "isnet-general-use", label: "General / Personas HD (ISNet)", sub: "Resolución 1024px para fotos reales y personas (~170 MB)" },
                    { id: "u2net", label: "U2Net Clásico (Suavizado)", sub: "Modelo estándar con anti-aliasing suavizado (~170 MB)" }
                ]

                delegate: Rectangle {
                    id: modelCard
                    required property var modelData
                    Layout.fillWidth: true
                    height: 42
                    radius: 8

                    readonly property bool isSelected: root.curModel === modelData.id

                    color: isSelected
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                    border.color: isSelected ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: 1

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        Rectangle {
                            width: 10
                            height: 10
                            radius: 5
                            color: modelCard.isSelected ? Theme.accent : "transparent"
                            border.color: modelCard.isSelected ? Theme.accent : Theme.muted
                            border.width: 1.5
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                text: modelCard.modelData.label
                                color: modelCard.isSelected ? Theme.accent : Theme.text
                                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                            }

                            Text {
                                text: modelCard.modelData.sub
                                color: Theme.muted
                                font { family: Theme.fontFamily; pixelSize: 8 }
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: (mouse) => {
                            if (root.stateRef && root.stateRef.selectedObjectId) {
                                var isShift = (mouse.modifiers & Qt.ShiftModifier) !== 0
                                if (isShift) {
                                    root.stateRef.setWallpaperMaskModelForScreen(root.stateRef.selectedObjectId, modelCard.modelData.id, root.effectiveScreenName)
                                } else {
                                    root.stateRef.setWallpaperMaskModel(root.stateRef.selectedObjectId, modelCard.modelData.id)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // 3. Ajuste de Borde (Tolerancia de Recorte / Choke)
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        Text {
            text: "Ajuste de Borde (Tolerancia de Recorte)"
            color: Theme.text
            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
        }

        Text {
            text: "Contrae milimétricamente la silueta para eliminar halos o bordes sobrantes del fondo."
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: 9 }
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: [
                    { choke: 1.5, label: "Ajustado (-1.5px)", sub: "Elimina el exceso y ciñe el corte al sujeto (Recomendado)" },
                    { choke: 2.5, label: "Ultra Ceñido (-2.5px)", sub: "Corte profundo sin ningún residuo de fondo" },
                    { choke: 0.0, label: "Neutro (0px)", sub: "Silueta directa de la IA sin contracción" }
                ]

                delegate: Rectangle {
                    id: chokeCard
                    required property var modelData
                    Layout.fillWidth: true
                    height: 40
                    radius: 8

                    readonly property bool isSelected: Math.abs(root.curChoke - modelData.choke) < 0.1

                    color: isSelected
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                    border.color: isSelected ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: 1

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        Rectangle {
                            width: 10
                            height: 10
                            radius: 5
                            color: chokeCard.isSelected ? Theme.accent : "transparent"
                            border.color: chokeCard.isSelected ? Theme.accent : Theme.muted
                            border.width: 1.5
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                text: chokeCard.modelData.label
                                color: chokeCard.isSelected ? Theme.accent : Theme.text
                                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                            }

                            Text {
                                text: chokeCard.modelData.sub
                                color: Theme.muted
                                font { family: Theme.fontFamily; pixelSize: 8 }
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.stateRef && root.stateRef.selectedObjectId) {
                                root.stateRef.setWallpaperMaskChoke(root.stateRef.selectedObjectId, chokeCard.modelData.choke)
                            }
                        }
                    }
                }
            }
        }
    }

    // 3b. Expansión y Difuminado Gradual (Feather estilo iPhone)
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4

        KitchenSinkSlider {
            label: "Difuminado / Expansión Gradual"
            propertyKey: "maskFeather"
            stateRef: root.stateRef
            value: root.stateRef ? root.stateRef.maskFeather : 0.0
            from: 0; to: 150; stepSize: 1; suffix: " px"
            onValueModified: val => {
                if (root.stateRef) {
                    root.stateRef.maskFeather = Math.max(0, val)
                }
            }
        }

        Text {
            text: "Expande la silueta hacia afuera transformando el recorte en un degradado suave de opacidad (compatible con expresiones [fx])."
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: 9 }
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
    }

    // 4. Invertir Máscara (Sujeto vs Fondo)
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4

        SquishySwitch {
            label: "Invertir Recorte (Fondo en Primer Plano)"
            checked: root.curInvert
            onToggled: val => {
                if (root.stateRef && root.stateRef.selectedObjectId) {
                    root.stateRef.setWallpaperMaskInverted(root.stateRef.selectedObjectId, val)
                }
            }
        }

        Text {
            text: root.curInvert
                ? "Invertido: El fondo/paisaje (ej. montañas o cielo) tapa a los elementos, mostrando los widgets dentro del sujeto."
                : "Normal: El sujeto principal (persona, personaje u objeto) tapa y recorta los elementos detrás de él."
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: 9 }
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
    }

    // 5. Elementos a Recortar (Reutiliza MaskingSection)
    MaskingSection {
        stateRef: root.stateRef
    }
}
