import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell.Widgets
import CripertoShell 1.0
import "../controls"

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
    readonly property int generationPercent: (typeof WallpaperMaskService !== "undefined") ? WallpaperMaskService.generationPercent : -1
    readonly property string generationTitle: (typeof WallpaperMaskService !== "undefined") ? WallpaperMaskService.generationTitle : ""
    readonly property string generationBody: (typeof WallpaperMaskService !== "undefined") ? WallpaperMaskService.generationBody : ""
    readonly property string generationModel: (typeof WallpaperMaskService !== "undefined") ? WallpaperMaskService.generationModel : ""
    readonly property string lastError: (typeof WallpaperMaskService !== "undefined") ? WallpaperMaskService.lastError : ""
    readonly property bool isWallpaperBlurred: (typeof LockscreenConfig !== "undefined" && LockscreenConfig.blurWallpaper)
    readonly property bool isWallpaperVideo: WallpaperConfig.isVideoFile(root.currentWallpaperPath)
    readonly property bool isMaskSuppressed: root.isWallpaperBlurred || root.isWallpaperVideo
    readonly property bool _windowVisible: root.Window.window ? root.Window.window.visible : true
    property bool _progressWatchActive: false

    function _syncProgressWatch() {
        if (typeof WallpaperMaskService === "undefined") return
        var want = root.visible && root._windowVisible
        if (want && !_progressWatchActive) {
            _progressWatchActive = true
            WallpaperMaskService.acquireProgressWatch()
        } else if (!want && _progressWatchActive) {
            _progressWatchActive = false
            WallpaperMaskService.releaseProgressWatch()
        }
    }

    // Ruta reactiva pura de la máscara para este monitor específico
    readonly property string maskPath: {
        if (root.isMaskSuppressed) return ""
        // 1. Primero la máscara del modelo seleccionado para este wallpaper
        if (typeof WallpaperMaskService !== "undefined" && root.currentWallpaperPath !== "") {
            var specM = WallpaperMaskService.getMaskPath(root.currentWallpaperPath, curModel, curInvert, curChoke)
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
    property bool _ensureScheduled: false
    function triggerEnsure() {
        if (!root.visible || root.isMaskSuppressed) return
        if (typeof WallpaperMaskService === "undefined") return
        if (_ensureScheduled) return
        _ensureScheduled = true
        Qt.callLater(function() {
            _ensureScheduled = false
            if (!root.visible || root.isMaskSuppressed || typeof WallpaperMaskService === "undefined") return
            var ensured = {}
            if (typeof Quickshell !== "undefined" && Quickshell.screens) {
                for (var i = 0; i < Quickshell.screens.length; i++) {
                    var scr = Quickshell.screens[i]
                    if (!scr || !scr.name) continue
                    var wp = root.stateRef ? root.stateRef.getWallpaperForScreen(scr.name) : ""
                    if (wp && wp !== "") {
                        if (WallpaperConfig.isVideoFile(wp)) continue
                        if (!ensured[wp]) {
                            ensured[wp] = true
                            var m = WallpaperMaskService.getEffectiveModelForWallpaper(wp, curModel)
                            WallpaperMaskService.ensureMask(wp, m, curInvert, curChoke, scr.name)
                        }
                    }
                }
            }
            // Fallback
            var anyEnsured = false
            for (var k in ensured) { anyEnsured = true; break }
            if (!anyEnsured && root.currentWallpaperPath !== "" && !root.isWallpaperVideo) {
                var fm = WallpaperMaskService.getEffectiveModelForWallpaper(root.currentWallpaperPath, curModel)
                WallpaperMaskService.ensureMask(root.currentWallpaperPath, fm, curInvert, curChoke)
            }
        })
    }

    onVisibleChanged: {
        _syncProgressWatch()
        if (visible) triggerEnsure()
    }

    on_WindowVisibleChanged: _syncProgressWatch()

    Component.onCompleted: {
        _syncProgressWatch()
        triggerEnsure()
    }

    Component.onDestruction: {
        if (_progressWatchActive && typeof WallpaperMaskService !== "undefined") {
            _progressWatchActive = false
            WallpaperMaskService.releaseProgressWatch()
        }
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

    SectionDivider { label: I18n.t("lockscreen.editor.wmask.title", "Background Cutout (Depth Effect)") }

    Text {
        text: I18n.t("lockscreen.editor.wmask.desc", "Uses neural networks (rembg) to separate background and subjects from your wallpaper, creating an iPhone-like depth effect.")
        color: Theme.muted
        font { family: Theme.fontFamily; pixelSize: 10 }
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }

    // Banner de advertencia cuando difuminar wallpapers está activo o video en vivo
    Rectangle {
        Layout.fillWidth: true
        visible: root.isMaskSuppressed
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
                text: root.isWallpaperBlurred
                    ? I18n.t("lockscreen.editor.mask_disabled_by_blur", "Wallpaper mask cutout is disabled because 'Blur wallpapers' is enabled in settings.")
                    : I18n.t("lockscreen.editor.mask_disabled_by_video", "Wallpaper mask cutout is disabled because this monitor uses a video wallpaper.")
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
        border.color: root.isMaskSuppressed
            ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.40)
            : (root.isGenerating
                ? Theme.warning
                : (root.maskPath !== "" ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)))
        border.width: (root.isGenerating || root.isMaskSuppressed) ? 1.5 : 1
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
                    color: root.isMaskSuppressed ? Theme.warning : (root.isGenerating ? Theme.warning : (root.maskPath !== "" ? Theme.accent : Theme.muted))

                    SequentialAnimation on opacity {
                        running: root.isGenerating && root.visible && (root.Window.window ? root.Window.window.visible : false) && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        loops: Animation.Infinite
                        NumberAnimation { from: 1.0; to: 0.3; duration: 600; easing.type: Easing.InOutQuad }
                        NumberAnimation { from: 0.3; to: 1.0; duration: 600; easing.type: Easing.InOutQuad }
                        onStopped: if (parent) parent.opacity = 1.0
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: root.isWallpaperBlurred
                                ? I18n.t("lockscreen.editor.wmask.blur_active", "Wallpaper blur active")
                                : (root.isWallpaperVideo
                                    ? I18n.t("config.lockscreen.mask_disabled_video_tile", "Disabled for video")
                                    : (root.isGenerating
                                        ? (root.generationTitle !== "" ? root.generationTitle : I18n.t("lockscreen.editor.wmask.generating", "Generating AI mask..."))
                                        : (root.maskPath !== ""
                                            ? I18n.t("lockscreen.editor.wmask.cached", "✓ Mask ready in cache")
                                            : (root.lastError !== "" ? I18n.t("lockscreen.editor.wmask.error", "❌ Generation error") : I18n.t("lockscreen.editor.wmask.pending", "Mask pending")))))
                            color: root.isMaskSuppressed ? Theme.warning : (root.isGenerating ? Theme.warning : (root.maskPath !== "" ? Theme.accent : (root.lastError !== "" ? Theme.danger : Theme.text)))
                            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                        }

                        Rectangle {
                            visible: root.isGenerating && root.generationPercent >= 0
                            implicitWidth: edPctTxt.implicitWidth + 10
                            implicitHeight: 17
                            radius: 8.5
                            color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.18)
                            border.color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.42)
                            border.width: 1

                            Text {
                                id: edPctTxt
                                anchors.centerIn: parent
                                text: root.generationPercent + "%"
                                color: Theme.warning
                                font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                            }
                        }
                    }

                    Text {
                        text: {
                            if (root.isWallpaperBlurred) {
                                return I18n.t("lockscreen.editor.wmask.blur_inactive", "Cutout has no effect with blurred wallpaper")
                            }
                            if (root.isWallpaperVideo) {
                                return I18n.t("lockscreen.editor.mask_disabled_by_video", "Wallpaper mask cutout is disabled because this monitor uses a video wallpaper.")
                            }
                            if (root.isGenerating) {
                                if (root.generationBody !== "") {
                                    var mSuffix = root.generationModel !== "" ? (" • " + root.generationModel) : ""
                                    return root.generationBody + mSuffix
                                }
                                return root.curModel + I18n.t("lockscreen.editor.wmask.bg_proc", " • processing in background...")
                            }
                            if (root.maskPath !== "") {
                                return (root.curInvert ? I18n.t("lockscreen.widgets.mask_badge_inverted", "Inverted Background") : I18n.t("lockscreen.widgets.mask_badge_subject", "Subject")) + " • " + root.curModel
                            }
                            return root.lastError !== "" ? root.lastError : I18n.t("lockscreen.editor.wmask.regen_hint", "Click Regenerate to process")
                        }
                        color: Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 9 }
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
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
                        text: I18n.t("wallpaper.mask.cancel_button", "Cancel")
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
                    enabled: !root.isGenerating && !root.isMaskSuppressed
                    opacity: enabled ? 1.0 : 0.4

                    Text {
                        id: regenTxt
                        anchors.centerIn: parent
                        text: I18n.t("lockscreen.editor.wmask.regen_btn", "Regenerate")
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

            // Barra de progreso real (%) durante generación (indeterminada solo en el arranque inicial)
            Item {
                visible: root.isGenerating
                Layout.fillWidth: true
                implicitHeight: root.generationPercent >= 0 ? 14 : 4

                NotificationProgressBar {
                    anchors.fill: parent
                    visible: root.generationPercent >= 0
                    progressValue: root.generationPercent
                    rowHeight: 14
                    barHeight: 5
                    barRadius: 2.5
                    labelPixelSize: 9
                }

                Rectangle {
                    anchors.fill: parent
                    visible: root.generationPercent < 0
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
                            running: root.isGenerating && root.generationPercent < 0 && root.visible && (root.Window.window ? root.Window.window.visible : false) && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            loops: Animation.Infinite
                            NumberAnimation { from: -progBar.width; to: progBar.parent ? progBar.parent.width : 300; duration: 1200; easing.type: Easing.InOutQuad }
                        }
                    }
                }
            }

            // Vista previa en miniatura de la máscara para este monitor
            Item {
                id: monThumbContainer
                visible: !root.isGenerating && root.maskPath !== ""
                Layout.fillWidth: true
                Layout.preferredHeight: 110

                ClippingRectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: 7
                    color: "#16161a"
                    clip: true

                    // Patrón de tablero de ajedrez
                    CheckerboardCanvas {
                        anchors.fill: parent
                        renderTarget: Canvas.FramebufferObject
                        cellSize: 10
                        lightColor: "#18181e"
                        darkColor: "#22222a"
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
                                        ? (I18n.t("lockscreen.editor.hud.monitor", "Monitor") + ": " + root.effectiveScreenName)
                                        : I18n.t("lockscreen.editor.wmask.preview", "Preview")
                                    return monThumbMa.containsMouse
                                        ? I18n.t("lockscreen.editor.wmask.click_enlarge", "Click to enlarge • ") + label
                                        : label
                                }
                                color: monThumbMa.containsMouse ? Theme.accent : Theme.muted
                                font { family: Theme.fontFamily; pixelSize: 8; bold: true }
                            }
                        }
                    }
                }

                Rectangle {
                    z: 5
                    anchors.fill: parent
                    radius: 8
                    color: "transparent"
                    border.color: monThumbMa.containsMouse ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: monThumbMa.containsMouse ? 1.5 : 1

                    Behavior on border.color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 150 }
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
        enabled: !root.isMaskSuppressed
        opacity: root.isMaskSuppressed ? 0.48 : 1.0

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: I18n.t("lockscreen.editor.wmask.ai_model", "AI Model")
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
            }
            Item { Layout.fillWidth: true }
            Text {
                text: I18n.t("lockscreen.editor.wmask.shift_hint", "Shift + Click: only %1").replace("%1", (root.effectiveScreenName || I18n.t("lockscreen.editor.wmask.this_monitor", "this monitor")))
                color: Theme.accent
                font { family: Theme.fontFamily; pixelSize: 8; bold: true }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: [
                    { id: "birefnet-general", label: I18n.t("lockscreen.editor.wmask.m_biref_l", "BiRefNet Ultra HD (Recommended)"), sub: I18n.t("lockscreen.editor.wmask.m_biref_s", "Ultra-fine edges and max resolution (~200 MB)") },
                    { id: "isnet-anime", label: I18n.t("lockscreen.editor.wmask.m_anime_l", "Anime / Illustration (ISNet HD)"), sub: I18n.t("lockscreen.editor.wmask.m_anime_s", "Great for drawings and anime (~170 MB)") },
                    { id: "isnet-general-use", label: I18n.t("lockscreen.editor.wmask.m_gen_l", "General / People HD (ISNet)"), sub: I18n.t("lockscreen.editor.wmask.m_gen_s", "1024px resolution for real photos and people (~170 MB)") },
                    { id: "u2net", label: I18n.t("lockscreen.editor.wmask.m_u2_l", "U2Net Classic (Smoothed)"), sub: I18n.t("lockscreen.editor.wmask.m_u2_s", "Standard model with smooth anti-aliasing (~170 MB)") }
                ]

                delegate: Rectangle {
                    id: modelCard
                    required property var modelData
                    Layout.fillWidth: true
                    height: 42
                    radius: 10

                    readonly property bool isSelected: root.curModel === modelData.id

                    color: isSelected
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                    border.color: isSelected ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: 1

                    HoverHandler { id: modelCardHov }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        RadioIndicator {
                            Layout.alignment: Qt.AlignVCenter
                            checked: modelCard.isSelected
                            hovered: modelCardHov.hovered
                            pressed: modelCardMA.pressed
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
                        id: modelCardMA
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
        enabled: !root.isMaskSuppressed
        opacity: root.isMaskSuppressed ? 0.48 : 1.0

        Text {
            text: I18n.t("lockscreen.editor.wmask.choke_title", "Edge Adjustment (Cutout Tolerance)")
            color: Theme.text
            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
        }

        Text {
            text: I18n.t("lockscreen.editor.wmask.choke_desc", "Sub-pixel silhouette contraction to eliminate background halos or fringes.")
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
                    { choke: 1.5, label: I18n.t("lockscreen.editor.wmask.c_tight_l", "Tight (-1.5px)"), sub: I18n.t("lockscreen.editor.wmask.c_tight_s", "Removes excess and hugs subject outline (Recommended)") },
                    { choke: 2.5, label: I18n.t("lockscreen.editor.wmask.c_ultra_l", "Ultra Tight (-2.5px)"), sub: I18n.t("lockscreen.editor.wmask.c_ultra_s", "Deep cut without any background residue") },
                    { choke: 0.0, label: I18n.t("lockscreen.editor.wmask.c_neutral_l", "Neutral (0px)"), sub: I18n.t("lockscreen.editor.wmask.c_neutral_s", "Direct AI silhouette with no contraction") }
                ]

                delegate: Rectangle {
                    id: chokeCard
                    required property var modelData
                    Layout.fillWidth: true
                    height: 40
                    radius: 10

                    readonly property bool isSelected: Math.abs(root.curChoke - modelData.choke) < 0.1

                    color: isSelected
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                    border.color: isSelected ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: 1

                    HoverHandler { id: chokeCardHov }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        RadioIndicator {
                            Layout.alignment: Qt.AlignVCenter
                            checked: chokeCard.isSelected
                            hovered: chokeCardHov.hovered
                            pressed: chokeCardMA.pressed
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
                        id: chokeCardMA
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
        enabled: !root.isMaskSuppressed
        opacity: root.isMaskSuppressed ? 0.48 : 1.0

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.wmask.feather", "Feather / Gradual Expansion")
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
            text: I18n.t("lockscreen.editor.wmask.feather_desc", "Expands silhouette outward turning cutout into a soft opacity gradient (supports [fx] expressions).")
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
        enabled: !root.isMaskSuppressed
        opacity: root.isMaskSuppressed ? 0.48 : 1.0

        SquishySwitch {
            label: I18n.t("lockscreen.editor.wmask.invert", "Invert Cutout (Background in Foreground)")
            checked: root.curInvert
            onToggled: val => {
                if (root.stateRef && root.stateRef.selectedObjectId) {
                    root.stateRef.setWallpaperMaskInverted(root.stateRef.selectedObjectId, val)
                }
            }
        }

        Text {
            text: root.curInvert
                ? I18n.t("lockscreen.editor.wmask.invert_on_desc", "Inverted: Background/scenery (e.g. mountains or sky) covers elements, showing widgets inside the subject.")
                : I18n.t("lockscreen.editor.wmask.invert_off_desc", "Normal: Main subject (person, character or object) covers and clips elements behind it.")
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: 9 }
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
    }

    // 5. Elementos a Recortar (Reutiliza MaskingSection)
    MaskingSection {
        stateRef: root.stateRef
        enabled: !root.isMaskSuppressed
        opacity: root.isMaskSuppressed ? 0.48 : 1.0
    }
}
