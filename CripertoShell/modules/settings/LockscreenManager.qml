// LockscreenManager.qml — Vista "Pantalla de bloqueo" para la Config App.
//
// Proporciona:
//   • 3 botones de acción rápida: Abrir editor, Iniciar una prueba y Bloquear pantalla.
//   • Switch para alternar la persistencia de requirePowerAuth en config/lockscreen.conf.
//   • Lista dinámica de presets con botones para Aplicar, Editar en editor y Borrar.

import "."
import CripertoShell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

Item {
    id: root

    property bool _progressWatchActive: false
    property string selectedMaskTarget: "all" // "all" | "<screenName>"
    property var presetMaskMeta: ({ hasMask: false, defaultMask: null, byScreen: ({}) })
    property int _presetLoadStage: 0

    property string lightboxUrl: ""
    property string lightboxTitle: ""
    property string lightboxBgMode: "checker" // "checker" | "dark" | "light"
    property real _bgBlurAmount: maskLightboxShell.isShowing ? 1.0 : 0.0

    Behavior on _bgBlurAmount {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
    }

    function _syncProgressWatch() {
        var want = root.visible && (typeof ConfigAppState !== "undefined" ? ConfigAppState.visible : true)
        if (want && !_progressWatchActive) {
            _progressWatchActive = true
            WallpaperMaskService.acquireProgressWatch()
        } else if (!want && _progressWatchActive) {
            _progressWatchActive = false
            WallpaperMaskService.releaseProgressWatch()
        }
    }

    function _refreshActivePresetSoon() {
        root._presetLoadStage = 0
        presetReloadTimer.restart()
    }

    onVisibleChanged: {
        _syncProgressWatch()
        if (visible) WallpaperConfig.refreshMonitorWallpapers()
    }

    Component.onCompleted: {
        LockscreenConfig.refreshPresets()
        WallpaperConfig.refreshMonitorWallpapers()
        _syncProgressWatch()
    }

    Component.onDestruction: {
        presetReloadTimer.stop()
        if (_progressWatchActive) {
            _progressWatchActive = false
            WallpaperMaskService.releaseProgressWatch()
        }
    }

    Connections {
        target: typeof ConfigAppState !== "undefined" ? ConfigAppState : null
        function onVisibleChanged() {
            root._syncProgressWatch()
            if (ConfigAppState.visible && root.visible) {
                WallpaperConfig.refreshMonitorWallpapers()
                root._refreshActivePresetSoon()
            }
        }
    }

    Connections {
        target: LockscreenConfig
        function onActivePresetChanged() { root._refreshActivePresetSoon() }
        function onPresetApplied() { root._refreshActivePresetSoon() }
    }

    Timer {
        id: presetReloadTimer
        interval: 90
        repeat: false
        onTriggered: activePresetFile.reload()
    }

    readonly property string _primaryPresetPath: LockscreenConfig.presetsDir + "/active.json"
    readonly property string _fallbackPresetPath: {
        var pName = LockscreenConfig.activePreset || "default"
        return LockscreenConfig.isBuiltinPreset(pName)
            ? (LockscreenConfig.fallbackPresetsDir + "/" + pName + ".json")
            : (LockscreenConfig.presetsDir + "/" + pName + ".json")
    }

    function _parsePresetMaskMeta(txt) {
        try {
            var parsed = JSON.parse(txt)
            var objs = (parsed && Array.isArray(parsed.objects)) ? parsed.objects : []
            var defMask = null
            var byScr = ({})
            var hasAny = false
            for (var i = 0; i < objs.length; i++) {
                var o = objs[i]
                if (!o || o.type !== "wallpaper_mask" || o.visible === false) continue
                hasAny = true
                var info = {
                    maskModelName: o.maskModelName || WallpaperMaskService.defaultModel,
                    invertMask: !!o.invertMask,
                    maskChoke: (o.maskChoke !== undefined && o.maskChoke !== null) ? Number(o.maskChoke) : WallpaperMaskService.defaultChoke
                }
                var ts = o.targetScreen || "all"
                if (ts !== "all" && ts !== "primary" && ts !== "secondary") {
                    byScr[ts] = info
                } else if (!defMask) {
                    defMask = info
                }
            }
            if (!defMask) {
                var keys = Object.keys(byScr)
                if (keys.length > 0) defMask = byScr[keys[0]]
            }
            root.presetMaskMeta = {
                hasMask: hasAny,
                defaultMask: defMask,
                byScreen: byScr
            }
        } catch(e) {
            root.presetMaskMeta = { hasMask: false, defaultMask: null, byScreen: ({}) }
        }
    }

    FileView {
        id: activePresetFile
        path: root._presetLoadStage === 0 ? root._primaryPresetPath : root._fallbackPresetPath
        preload: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            var txt = text()
            if (!txt || txt.trim() === "") {
                if (root._presetLoadStage === 0) root._presetLoadStage = 1
                return
            }
            root._parsePresetMaskMeta(txt)
        }
        onLoadFailed: {
            if (root._presetLoadStage === 0) {
                root._presetLoadStage = 1
            } else {
                root.presetMaskMeta = { hasMask: false, defaultMask: null, byScreen: ({}) }
            }
        }
    }

    FileView {
        id: fallbackWallpaperFile
        path: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/qs-wallpaper/current"
        preload: true
        watchChanges: true
        printErrors: false
        property string currentPath: ""
        onLoaded: {
            var raw = text() || ""
            currentPath = WallpaperMaskService.cleanPath(raw)
        }
        onFileChanged: reload()
    }

    readonly property var aiModelCatalog: [
        { id: "birefnet-general", label: I18n.t("lockscreen.editor.wmask.m_biref_l", "BiRefNet Ultra HD (Recomendado)"), sub: I18n.t("lockscreen.editor.wmask.m_biref_s", "Bordes ultra finos y máxima resolución (~200 MB)") },
        { id: "isnet-anime", label: I18n.t("lockscreen.editor.wmask.m_anime_l", "Anime / Ilustración (ISNet HD)"), sub: I18n.t("lockscreen.editor.wmask.m_anime_s", "Excelente para dibujos y anime (~170 MB)") },
        { id: "isnet-general-use", label: I18n.t("lockscreen.editor.wmask.m_gen_l", "General / Personas HD (ISNet)"), sub: I18n.t("lockscreen.editor.wmask.m_gen_s", "Resolución 1024px para fotos reales y personas (~170 MB)") },
        { id: "u2net", label: I18n.t("lockscreen.editor.wmask.m_u2_l", "U2Net Clásico (Suavizado)"), sub: I18n.t("lockscreen.editor.wmask.m_u2_s", "Modelo estándar con anti-aliasing suavizado (~170 MB)") }
    ]

    readonly property var monitorEntries: {
        var _mw = WallpaperConfig.monitorWallpapers
        var _cv = WallpaperMaskService.cacheVersion
        var _fb = fallbackWallpaperFile.currentPath
        var _pm = root.presetMaskMeta
        var screens = (typeof Quickshell !== "undefined" && Quickshell.screens) ? Quickshell.screens : []
        var out = []
        if (screens && screens.length > 0) {
            for (var i = 0; i < screens.length; i++) {
                var sc = screens[i]
                if (!sc || !sc.name) continue
                var sName = sc.name
                var wp = WallpaperMaskService.cleanPath(WallpaperConfig.getWallpaperForMonitor(sName) || _fb || "")
                var isVid = WallpaperConfig.isVideoFile(wp)
                var maskSrc = isVid ? "" : wp
                var perScr = (_pm && _pm.byScreen && _pm.byScreen[sName]) ? _pm.byScreen[sName] : null
                var baseObj = perScr || (_pm ? _pm.defaultMask : null)
                var inv = baseObj ? !!baseObj.invertMask : false
                var chokeVal = (baseObj && baseObj.maskChoke !== undefined && baseObj.maskChoke !== null) ? baseObj.maskChoke : WallpaperMaskService.defaultChoke
                var fallbackModel = (baseObj && baseObj.maskModelName) ? baseObj.maskModelName : WallpaperMaskService.defaultModel
                var effModel = maskSrc !== "" ? WallpaperMaskService.getEffectiveModelForWallpaper(maskSrc, fallbackModel) : fallbackModel
                var maskPath = maskSrc !== "" ? WallpaperMaskService.getMaskPath(maskSrc, effModel, inv, chokeVal) : ""
                out.push({
                    screenName: sName,
                    width: sc.width || 1920,
                    height: sc.height || 1080,
                    wallpaperPath: wp,
                    maskSourcePath: maskSrc,
                    isVideo: isVid,
                    wallpaperName: WallpaperMaskService._basename(wp),
                    effectiveModel: effModel,
                    invertMask: inv,
                    maskChoke: chokeVal,
                    maskPath: maskPath
                })
            }
        }
        if (out.length === 0) {
            var wpFb = _fb || ""
            var isVidFb = WallpaperConfig.isVideoFile(wpFb)
            var maskSrcFb = isVidFb ? "" : wpFb
            var bObj = _pm ? _pm.defaultMask : null
            var invFb = bObj ? !!bObj.invertMask : false
            var chFb = (bObj && bObj.maskChoke !== undefined && bObj.maskChoke !== null) ? bObj.maskChoke : WallpaperMaskService.defaultChoke
            var fmFb = (bObj && bObj.maskModelName) ? bObj.maskModelName : WallpaperMaskService.defaultModel
            var effFb = maskSrcFb !== "" ? WallpaperMaskService.getEffectiveModelForWallpaper(maskSrcFb, fmFb) : fmFb
            var mpFb = maskSrcFb !== "" ? WallpaperMaskService.getMaskPath(maskSrcFb, effFb, invFb, chFb) : ""
            out.push({
                screenName: "",
                width: 1920,
                height: 1080,
                wallpaperPath: wpFb,
                maskSourcePath: maskSrcFb,
                isVideo: isVidFb,
                wallpaperName: WallpaperMaskService._basename(wpFb),
                effectiveModel: effFb,
                invertMask: invFb,
                maskChoke: chFb,
                maskPath: mpFb
            })
        }
        return out
    }

    readonly property string effectiveMaskTarget: {
        var entries = root.monitorEntries
        if (entries.length <= 1) return "all"
        if (root.selectedMaskTarget === "all") return "all"
        for (var i = 0; i < entries.length; i++) {
            if (entries[i].screenName === root.selectedMaskTarget) return root.selectedMaskTarget
        }
        return "all"
    }

    readonly property var targetedEntries: {
        var entries = root.monitorEntries
        if (root.effectiveMaskTarget === "all") return entries
        var out = []
        for (var i = 0; i < entries.length; i++) {
            if (entries[i].screenName === root.effectiveMaskTarget) out.push(entries[i])
        }
        return out.length > 0 ? out : entries
    }

    readonly property bool allTargetedVideos: {
        var list = root.targetedEntries
        if (list.length === 0) return false
        for (var i = 0; i < list.length; i++) {
            if (!list[i].isVideo) return false
        }
        return true
    }

    readonly property bool someTargetedVideos: {
        var list = root.targetedEntries
        for (var i = 0; i < list.length; i++) {
            if (list[i].isVideo) return true
        }
        return false
    }

    readonly property bool anyTargetedImage: {
        var list = root.targetedEntries
        for (var i = 0; i < list.length; i++) {
            if (list[i].wallpaperPath !== "" && !list[i].isVideo) return true
        }
        return false
    }

    readonly property string omittedVideoScreens: {
        var list = root.targetedEntries
        var names = []
        for (var i = 0; i < list.length; i++) {
            if (list[i].isVideo) {
                names.push(list[i].screenName !== "" ? list[i].screenName : I18n.t("lockscreen.editor.wmask.this_monitor", "este monitor"))
            }
        }
        return names.join(", ")
    }

    readonly property bool hasAnyWallpaper: {
        var entries = root.monitorEntries
        for (var i = 0; i < entries.length; i++) {
            if (entries[i].wallpaperPath !== "") return true
        }
        return false
    }

    readonly property bool allReadyMasks: {
        var entries = root.targetedEntries
        var hasImage = false
        for (var i = 0; i < entries.length; i++) {
            if (entries[i].isVideo) continue
            if (entries[i].wallpaperPath === "") return false
            hasImage = true
            if (entries[i].maskPath === "") return false
        }
        return hasImage
    }

    readonly property bool anyReadyMask: {
        var entries = root.monitorEntries
        for (var i = 0; i < entries.length; i++) {
            if (!entries[i].isVideo && entries[i].maskPath !== "") return true
        }
        return false
    }

    function isModelSelectedForTarget(modelId) {
        var list = root.targetedEntries
        var hasImage = false
        for (var i = 0; i < list.length; i++) {
            if (list[i].isVideo) continue
            hasImage = true
            if (list[i].effectiveModel !== modelId) return false
        }
        return hasImage
    }

    function screensUsingModel(modelId) {
        var entries = root.monitorEntries
        var names = []
        for (var i = 0; i < entries.length; i++) {
            if (!entries[i].isVideo && entries[i].effectiveModel === modelId && entries[i].screenName !== "") {
                names.push(entries[i].screenName)
            }
        }
        return names
    }

    function isModelCachedForTarget(modelId) {
        var _cv = WallpaperMaskService.cacheVersion
        var list = root.targetedEntries
        var hasWp = false
        for (var i = 0; i < list.length; i++) {
            var e = list[i]
            if (!e.wallpaperPath || e.isVideo) continue
            hasWp = true
            if (WallpaperMaskService.getMaskPath(e.wallpaperPath, modelId, e.invertMask, e.maskChoke) === "") {
                return false
            }
        }
        return hasWp
    }

    function applyAiModelToTarget(modelId) {
        if (!modelId) return
        var list = root.targetedEntries
        var seen = ({})
        for (var i = 0; i < list.length; i++) {
            var e = list[i]
            var src = e.wallpaperPath
            if (!src || e.isVideo || WallpaperConfig.isVideoFile(src)) continue
            WallpaperMaskService.setWallpaperModel(src, modelId)
            if (!LockscreenConfig.blurWallpaper && !seen[src]) {
                seen[src] = true
                WallpaperMaskService.ensureMask(src, modelId, e.invertMask, e.maskChoke, e.screenName)
            }
        }
    }

    function regenerateTargetMasks() {
        if (LockscreenConfig.blurWallpaper) return
        var list = root.targetedEntries
        var seen = ({})
        for (var i = 0; i < list.length; i++) {
            var e = list[i]
            var src = e.wallpaperPath
            if (!src || e.isVideo || WallpaperConfig.isVideoFile(src) || seen[src]) continue
            seen[src] = true
            WallpaperMaskService.requestGeneration(src, e.effectiveModel, e.invertMask, true, e.maskChoke, e.screenName)
        }
    }

    function generateEntryMask(entry) {
        if (!entry || LockscreenConfig.blurWallpaper || entry.isVideo) return
        var src = entry.wallpaperPath
        if (!src || WallpaperConfig.isVideoFile(src)) return
        WallpaperMaskService.ensureMask(src, entry.effectiveModel, entry.invertMask, entry.maskChoke, entry.screenName)
    }

    function openMaskLightbox(entry, originItem) {
        if (!entry || !entry.maskPath) return
        var modeTxt = entry.invertMask
            ? I18n.t("lockscreen.widgets.mask_badge_inverted", "Fondo Invertido")
            : I18n.t("lockscreen.widgets.mask_badge_subject", "Sujeto")
        root.lightboxTitle = (entry.screenName !== "" ? (entry.screenName + " • ") : "") + modeTxt + " • " + entry.effectiveModel
        root.lightboxUrl = "file://" + entry.maskPath
        maskLightboxShell.openFrom(originItem || null)
    }

    // Invocaciones de Procesos Desacoplados
    function openEditor() {
        var qmlImport = (Quickshell.env("HOME") || "") + "/.config/quickshell:" + (Quickshell.env("HOME") || "") + "/.config"
        Quickshell.execDetached(["env", "-u", "QS_CONFIG_NAME", "QS_LOCK_EDIT=1", "QML_IMPORT_PATH=" + qmlImport, "qs", "-p", Quickshell.shellDir.toString().replace("file://", "") + "/modules/lockscreen/shell.qml"])
    }

    function startTest() {
        var qmlImport = (Quickshell.env("HOME") || "") + "/.config/quickshell:" + (Quickshell.env("HOME") || "") + "/.config"
        var cfgName = Quickshell.env("QS_CONFIG_NAME") || "CripertoShell"
        var shellFile = Quickshell.shellDir.toString().replace("file://", "") + "/modules/lockscreen/shell.qml"
        Quickshell.execDetached([
            "sh", "-c",
            "qs -c \"$1\" ipc call lockscreen test >/dev/null 2>&1 || exec env -u QS_CONFIG_NAME QS_LOCK_TEST=1 QML_IMPORT_PATH=\"$2\" qs -p \"$3\"",
            "_", cfgName, qmlImport, shellFile
        ])
    }

    function lockScreen() {
        Quickshell.execDetached(["loginctl", "lock-session"])
    }

    // Componentes Reutilizables de Interfaz

    // 1. Botón Estilizado Rectangular (Estilo base unificado)
    component StyledButton: SettingsActionButton {
        implicitHeight: 32
        fontSize: 12
        iconSize: 14
        horizontalPadding: 28
    }

    // 2. Botón de Ícono Compacto Cuadrado con Tooltip (Editar / Borrar)
    component IconButton: SettingsActionButton {
        property color iconColor: Theme.text
        btnColor: iconColor
        textColor: iconColor
        implicitWidth: 32
        implicitHeight: 32
        iconSize: 16
    }

    // 4. Tarjeta Interactiva de Acción Rápida
    component ActionCard: Rectangle {
        id: card
        property string title: ""
        property string description: ""
        property string actionText: ""
        property string iconSource: ""
        property color accentColor: Theme.accent
        signal clicked()

        Layout.fillWidth: true
        implicitHeight: cardContent.implicitHeight + 24
        radius: 10
        color: cardMouse.pressed
            ? Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.40)
            : cardHov.hovered
              ? Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.25)
              : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.12)

        border.color: cardHov.hovered
            ? Qt.hsva(card.accentColor.hsvHue, card.accentColor.hsvSaturation, card.accentColor.hsvValue, 0.40)
            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
        border.width: 1

        scale: cardMouse.pressed ? 0.985 : 1.0

        Behavior on color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 150 }
        }
        Behavior on border.color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 150 }
        }
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
        }

        HoverHandler { id: cardHov }

        MouseArea {
            id: cardMouse
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: card.clicked()
        }

        RowLayout {
            id: cardContent
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 14

            // Ícono ilustrativo en contenedor
            Rectangle {
                width: 42; height: 42; radius: 8
                Layout.alignment: Qt.AlignVCenter
                color: Qt.hsva(card.accentColor.hsvHue, card.accentColor.hsvSaturation, card.accentColor.hsvValue, 0.15)
                border.color: Qt.hsva(card.accentColor.hsvHue, card.accentColor.hsvSaturation, card.accentColor.hsvValue, 0.25)
                border.width: 1

                Image {
                    anchors.centerIn: parent
                    width: 22; height: 22
                    sourceSize: Qt.size(22, 22)
                    source: card.iconSource
                    smooth: true
                    mipmap: true
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: card.accentColor
                    }
                }
            }

            // Textos informativos
            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 3

                Text {
                    text: card.title
                    color: Theme.text
                    font {
                        pixelSize: Theme.fontSizeSubheading
                        bold: true
                        family: Theme.fontFamily
                    }
                }

                Text {
                    text: card.description
                    color: Theme.muted
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    font {
                        pixelSize: Theme.fontSizeBodySecondary
                        family: Theme.fontFamily
                    }
                }
            }

            // Botón de acción con estilo rectangular refinado
            StyledButton {
                Layout.alignment: Qt.AlignVCenter
                text: card.actionText
                btnColor: card.accentColor
                onClicked: card.clicked()
            }
        }
    }

    // Layout Principal
    Flickable {
        id: scroll
        anchors.fill: parent
        contentHeight: mainCol.implicitHeight + 36
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        enabled: !maskLightboxShell.modalActive
        opacity: 1.0 - (0.55 * root._bgBlurAmount)
        layer.enabled: root._bgBlurAmount > 0.005 && HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive

        layer.effect: MultiEffect {
            autoPaddingEnabled: false
            blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
            blur: 0.78 * root._bgBlurAmount
            blurMax: HyprlandConfig.quickshellBlurMax
        }

        ScrollBar.vertical: CustomScrollBar { id: vbar }

        ColumnLayout {
            id: mainCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 10
            anchors.rightMargin: 10 + vbar.reservedSpace
            spacing: 12

            // Cabecera del Módulo
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 4
                spacing: 4

                Text {
                    text: I18n.t("config.lockscreen.title", "Pantalla de bloqueo")
                    color: Theme.text
                    font {
                        pixelSize: 22
                        bold: true
                        family: Theme.fontFamilyDisplay
                    }
                }

                Text {
                    text: I18n.t("config.lockscreen.subtitle", "Personalización visual, pruebas y autenticación de energía")
                    color: Theme.muted
                    font {
                        pixelSize: Theme.fontSizeBodySecondary
                        family: Theme.fontFamily
                    }
                }
            }

            // Sección 1: Acciones Rápidas
            SettingsHeader {
                topSpacing: 12; bottomSpacing: 6; titlePixelSize: Theme.fontSizeBodySecondary
                title: I18n.t("config.lockscreen.actions_header", "Acciones rápidas")
            }

            ActionCard {
                title: I18n.t("config.lockscreen.open_editor", "Abrir editor")
                description: I18n.t("config.lockscreen.open_editor_desc", "Inicia el entorno visual para personalizar y posicionar elementos del lockscreen")
                actionText: I18n.t("config.lockscreen.open_btn", "Lanzar")
                iconSource: Theme.iconsPath + "edit.svg"
                accentColor: Theme.accent
                onClicked: root.openEditor()
            }

            ActionCard {
                title: I18n.t("config.lockscreen.start_test", "Iniciar una prueba")
                description: I18n.t("config.lockscreen.start_test_desc", "Prueba el lockscreen en modo overlay sin bloquear la sesión (Escape para salir)")
                actionText: I18n.t("config.lockscreen.test_btn", "Probar")
                iconSource: Theme.iconsPath + "play.svg"
                accentColor: Theme.success
                onClicked: root.startTest()
            }

            ActionCard {
                title: I18n.t("config.lockscreen.lock_screen", "Bloquear pantalla")
                description: I18n.t("config.lockscreen.lock_screen_desc", "Bloquea la sesión inmediatamente mediante el protocolo seguro de Wayland")
                actionText: I18n.t("config.lockscreen.lock_btn", "Bloquear")
                iconSource: Theme.iconsPath + "lock.svg"
                accentColor: Theme.warning
                onClicked: root.lockScreen()
            }

            // Sección 2: Seguridad y Autenticación
            SettingsHeader {
                topSpacing: 12; bottomSpacing: 6; titlePixelSize: Theme.fontSizeBodySecondary
                title: I18n.t("config.lockscreen.security_header", "Seguridad y Autenticación")
            }

            SettingsRow {
                id: rowPowerAuth
                hoverHighlight: true
                clickable: true
                title: I18n.t("config.lockscreen.require_power_auth", "Requerir contraseña para acciones de energía")
                comment: I18n.t("config.lockscreen.require_power_auth_desc", "Solicitar confirmación de contraseña antes de apagar, reiniciar, suspender o cerrar sesión")
                onClicked: LockscreenConfig.requirePowerAuth = !LockscreenConfig.requirePowerAuth
                SettingsSwitch {
                    checked: LockscreenConfig.requirePowerAuth
                    externalPressed: rowPowerAuth.pressed
                    onToggled: LockscreenConfig.requirePowerAuth = !LockscreenConfig.requirePowerAuth
                }
            }

            SettingsRow {
                id: rowFingerprint
                hoverHighlight: true
                clickable: true
                title: I18n.t("config.lockscreen.enable_fingerprint", "Desbloqueo con huella dactilar")
                comment: I18n.t("config.lockscreen.enable_fingerprint_desc", "Usar fprintd en paralelo a la contraseña si hay un lector y dedos registrados")
                onClicked: LockscreenConfig.enableFingerprint = !LockscreenConfig.enableFingerprint
                SettingsSwitch {
                    checked: LockscreenConfig.enableFingerprint
                    externalPressed: rowFingerprint.pressed
                    onToggled: LockscreenConfig.enableFingerprint = !LockscreenConfig.enableFingerprint
                }
            }

            SettingsRow {
                id: rowNotifDismiss
                hoverHighlight: true
                clickable: true
                title: I18n.t("config.lockscreen.allow_notif_dismiss", "Permitir borrar notificaciones bloqueado")
                comment: I18n.t("config.lockscreen.allow_notif_dismiss_desc", "Habilita deslizar o usar el botón X para descartar notificaciones sin desbloquear")
                onClicked: LockscreenConfig.allowNotifDismissOnLock = !LockscreenConfig.allowNotifDismissOnLock
                SettingsSwitch {
                    checked: LockscreenConfig.allowNotifDismissOnLock
                    externalPressed: rowNotifDismiss.pressed
                    onToggled: LockscreenConfig.allowNotifDismissOnLock = !LockscreenConfig.allowNotifDismissOnLock
                }
            }

            SettingsSegmentedPicker {
                Layout.topMargin: 2
                Layout.bottomMargin: 4
                title: I18n.t("config.lockscreen.notif_privacy_mode", "Privacidad de notificaciones en lockscreen")
                currentValue: LockscreenConfig.notifPrivacyMode || "hide_body"
                options: [
                    { "value": "full",       "label": I18n.t("config.lockscreen.notif_priv_full", "Completa") },
                    { "value": "hide_body",  "label": I18n.t("config.lockscreen.notif_priv_hide_body", "Ocultar contenido") },
                    { "value": "count_only", "label": I18n.t("config.lockscreen.notif_priv_count", "Privacidad máxima") }
                ]
                onSelected: val => { LockscreenConfig.notifPrivacyMode = val }
            }

            SettingsRow {
                id: rowIdleDpms
                hoverHighlight: true
                clickable: true
                title: I18n.t("config.lockscreen.idle_dpms_enabled", "Atenuar y apagar pantalla al estar bloqueado")
                comment: I18n.t("config.lockscreen.idle_dpms_enabled_desc", "Atenúa el lockscreen y apaga los monitores por DPMS tras inactividad")
                onClicked: LockscreenConfig.lockIdleDpmsEnabled = !LockscreenConfig.lockIdleDpmsEnabled
                SettingsSwitch {
                    checked: LockscreenConfig.lockIdleDpmsEnabled
                    externalPressed: rowIdleDpms.pressed
                    onToggled: LockscreenConfig.lockIdleDpmsEnabled = !LockscreenConfig.lockIdleDpmsEnabled
                }
            }

            SettingsSlider {
                visible: LockscreenConfig.lockIdleDpmsEnabled
                Layout.leftMargin: 12
                title: I18n.t("config.lockscreen.idle_dim_seconds", "Espera para atenuar (s)")
                value: LockscreenConfig.lockIdleDimSeconds
                minVal: 0
                maxVal: 600
                stepSize: 5
                suffix: " s"
                onMoved: newVal => LockscreenConfig.lockIdleDimSeconds = Math.round(newVal)
            }

            SettingsSlider {
                visible: LockscreenConfig.lockIdleDpmsEnabled
                Layout.leftMargin: 12
                title: I18n.t("config.lockscreen.idle_dpms_seconds", "Espera para apagar pantalla (DPMS)")
                value: LockscreenConfig.lockIdleDpmsSeconds
                minVal: 5
                maxVal: 1800
                stepSize: 5
                suffix: " s"
                onMoved: newVal => LockscreenConfig.lockIdleDpmsSeconds = Math.round(newVal)
            }

            // Sección: Fondo y Apariencia
            SettingsHeader {
                topSpacing: 12; bottomSpacing: 6; titlePixelSize: Theme.fontSizeBodySecondary
                title: I18n.t("config.lockscreen.appearance_header", "Fondo y Apariencia")
            }

            SettingsRow {
                id: rowBlurWallpaper
                hoverHighlight: true
                clickable: true
                title: I18n.t("config.lockscreen.blur_wallpaper", "Difuminar wallpapers")
                comment: I18n.t("config.lockscreen.blur_wallpaper_desc", "Difumina el fondo de pantalla en el lockscreen en todos los modos (desactiva el recorte de máscara)")
                onClicked: LockscreenConfig.blurWallpaper = !LockscreenConfig.blurWallpaper
                SettingsSwitch {
                    checked: LockscreenConfig.blurWallpaper
                    externalPressed: rowBlurWallpaper.pressed
                    onToggled: LockscreenConfig.blurWallpaper = !LockscreenConfig.blurWallpaper
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: I18n.t("config.lockscreen.video_mode", "Video en pantalla de bloqueo")
                        color: Theme.text
                        font { pixelSize: 13; family: Theme.fontFamily }
                    }
                    Text {
                        text: I18n.t("config.lockscreen.video_mode_desc", "Reproduce el video en el mismo frame del escritorio (desactiva máscara rembg) o usa el frame de portada congelado.")
                        color: Theme.muted
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }

                SettingsSegmentedPicker {
                    currentValue: LockscreenConfig.lockscreenVideoMode
                    options: [
                        { value: "live", label: I18n.t("config.lockscreen.video_mode_live", "Video en vivo") },
                        { value: "poster", label: I18n.t("config.lockscreen.video_mode_poster", "Poster estático") }
                    ]
                    onSelected: val => LockscreenConfig.lockscreenVideoMode = val
                }
            }

            ColumnLayout {
                visible: LockscreenConfig.lockscreenVideoMode === "live"
                Layout.fillWidth: true
                spacing: 6

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: I18n.t("config.lockscreen.video_glass", "Liquid Glass sobre video")
                        color: Theme.text
                        font { pixelSize: 13; family: Theme.fontFamily }
                    }
                    Text {
                        text: I18n.t("config.lockscreen.video_glass_desc", "Usa la portada cacheada (menos GPU) o refracta el video en tiempo real.")
                        color: Theme.muted
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }

                SettingsSegmentedPicker {
                    currentValue: LockscreenConfig.lockscreenVideoGlass
                    options: [
                        { value: "live", label: I18n.t("config.lockscreen.video_glass_live", "En vivo (más GPU)") },
                        { value: "poster", label: I18n.t("config.lockscreen.video_glass_poster", "Poster estático") }
                    ]
                    onSelected: val => LockscreenConfig.lockscreenVideoGlass = val
                }
            }

            // Subsección: Recorte de Fondo con IA (Previsualización, Progreso y Modelo)
            SettingsHeader {
                topSpacing: 12; bottomSpacing: 4; titlePixelSize: Theme.fontSizeBodySecondary
                title: I18n.t("config.lockscreen.cutout_header", "Recorte de fondo (Efecto de profundidad)")
            }

            Text {
                text: I18n.t("lockscreen.editor.wmask.desc", "Utiliza redes neuronales (rembg) para separar el fondo y los sujetos de tu fondo de pantalla, creando un efecto de profundidad tipo iPhone.")
                color: Theme.muted
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                font {
                    pixelSize: Theme.fontSizeBodySecondary
                    family: Theme.fontFamily
                }
            }

            // Banner de advertencia cuando difuminar wallpapers está activo
            Rectangle {
                visible: LockscreenConfig.blurWallpaper
                Layout.fillWidth: true
                implicitHeight: blurWarnRow.implicitHeight + 18
                radius: 10
                color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.14)
                border.color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.38)
                border.width: 1

                RowLayout {
                    id: blurWarnRow
                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                        margins: 10
                    }
                    spacing: 10

                    Image {
                        width: 16; height: 16
                        source: Theme.iconsPath + "alert.svg"
                        sourceSize: Qt.size(16, 16)
                        Layout.alignment: Qt.AlignVCenter
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.warning
                        }
                    }

                    Text {
                        text: I18n.t("lockscreen.editor.mask_disabled_by_blur", "El recorte de máscara está desactivado porque 'Difuminar wallpapers' está activo en la configuración.")
                        color: Theme.text
                        font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }
            }

            // Banner de advertencia cuando todos los monitores objetivo usan video
            Rectangle {
                visible: !LockscreenConfig.blurWallpaper && root.allTargetedVideos
                Layout.fillWidth: true
                implicitHeight: videoAllWarnRow.implicitHeight + 18
                radius: 10
                color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.14)
                border.color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.38)
                border.width: 1

                RowLayout {
                    id: videoAllWarnRow
                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                        margins: 10
                    }
                    spacing: 10

                    Image {
                        width: 16; height: 16
                        source: Theme.iconsPath + "videocam.svg"
                        sourceSize: Qt.size(16, 16)
                        Layout.alignment: Qt.AlignVCenter
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.warning
                        }
                    }

                    Text {
                        text: I18n.t("config.lockscreen.mask_disabled_by_video_all", "El recorte de máscara está desactivado porque el fondo seleccionado es un video.")
                        color: Theme.text
                        font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }
            }

            // Nota informativa en modo mixto (algunos monitores con video y otros con imagen)
            Rectangle {
                visible: !LockscreenConfig.blurWallpaper && root.someTargetedVideos && root.anyTargetedImage
                Layout.fillWidth: true
                implicitHeight: videoMixedNoteRow.implicitHeight + 16
                radius: 8
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.08)
                border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                border.width: 1

                RowLayout {
                    id: videoMixedNoteRow
                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                        margins: 8
                    }
                    spacing: 8

                    Image {
                        width: 14; height: 14
                        source: Theme.iconsPath + "videocam.svg"
                        sourceSize: Qt.size(14, 14)
                        Layout.alignment: Qt.AlignVCenter
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.accent
                        }
                    }

                    Text {
                        text: I18n.t("config.lockscreen.mask_disabled_by_video_mixed", "Omitiendo pantallas con video (%1); el recorte solo se aplica a fondos de imagen.").replace("%1", root.omittedVideoScreens)
                        color: Theme.muted
                        font { pixelSize: Theme.fontSizeSmall; family: Theme.fontFamily }
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }
            }

            // Nota informativa si el preset activo no incluye capa de recorte
            Rectangle {
                visible: !LockscreenConfig.blurWallpaper && !root.allTargetedVideos && !root.presetMaskMeta.hasMask
                Layout.fillWidth: true
                implicitHeight: presetNoteRow.implicitHeight + 16
                radius: 8
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.08)
                border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                border.width: 1

                RowLayout {
                    id: presetNoteRow
                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                        margins: 8
                    }
                    spacing: 8

                    Image {
                        width: 14; height: 14
                        source: Theme.iconsPath + "info.svg"
                        sourceSize: Qt.size(14, 14)
                        Layout.alignment: Qt.AlignVCenter
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.accent
                        }
                    }

                    Text {
                        text: I18n.t("config.lockscreen.preset_no_cutout_note", "El preset activo no incluye una capa de recorte de fondo; igual podés previsualizar y pregenerar la máscara por modelo.")
                        color: Theme.muted
                        font { pixelSize: Theme.fontSizeSmall; family: Theme.fontFamily }
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }
            }

            // Tarjeta de Estado, Progreso (%) estilo notificación y Vistas Previas de todos los monitores
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: cutoutCardCol.implicitHeight + 28
                radius: 10
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.14)
                border.color: (LockscreenConfig.blurWallpaper || root.allTargetedVideos)
                    ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.35)
                    : (WallpaperMaskService.isGenerating
                        ? Theme.warning
                        : (root.anyReadyMask
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)))
                border.width: (WallpaperMaskService.isGenerating || LockscreenConfig.blurWallpaper || root.allTargetedVideos) ? 1.5 : 1

                Behavior on border.color {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    ColorAnimation { duration: 180 }
                }

                ColumnLayout {
                    id: cutoutCardCol
                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                        margins: 14
                    }
                    spacing: 12

                    // Fila superior: estado + info de notificación (título, cuerpo, %) + Cancelar / Regenerar
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Rectangle {
                            width: 10; height: 10; radius: 5
                            Layout.alignment: Qt.AlignVCenter
                            color: (LockscreenConfig.blurWallpaper || root.allTargetedVideos)
                                ? Theme.warning
                                : (WallpaperMaskService.isGenerating
                                    ? Theme.warning
                                    : (root.allReadyMasks
                                        ? Theme.accent
                                        : (WallpaperMaskService.lastError !== "" ? Theme.danger : Theme.muted)))

                            SequentialAnimation on opacity {
                                running: WallpaperMaskService.isGenerating && root.visible && (root.Window.window ? root.Window.window.visible : false) && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                loops: Animation.Infinite
                                NumberAnimation { from: 1.0; to: 0.25; duration: 600; easing.type: Easing.InOutQuad }
                                NumberAnimation { from: 0.25; to: 1.0; duration: 600; easing.type: Easing.InOutQuad }
                                onStopped: if (parent) parent.opacity = 1.0
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Text {
                                    text: LockscreenConfig.blurWallpaper
                                        ? I18n.t("lockscreen.editor.wmask.blur_active", "Difuminar wallpapers activo")
                                        : (root.allTargetedVideos
                                            ? I18n.t("config.lockscreen.mask_disabled_video_tile", "Desactivada por video")
                                            : (WallpaperMaskService.isGenerating
                                                ? (WallpaperMaskService.generationTitle !== ""
                                                    ? WallpaperMaskService.generationTitle
                                                    : I18n.t("wallpaper.mask.generating_title", "Generando máscara de recorte"))
                                                : (root.allReadyMasks
                                                    ? I18n.t("lockscreen.editor.wmask.cached", "✓ Máscara lista en caché")
                                                    : (WallpaperMaskService.lastError !== ""
                                                        ? I18n.t("lockscreen.editor.wmask.error", "❌ Error en generación")
                                                        : I18n.t("lockscreen.editor.wmask.pending", "Máscara pendiente")))))
                                    color: (LockscreenConfig.blurWallpaper || root.allTargetedVideos)
                                        ? Theme.warning
                                        : (WallpaperMaskService.isGenerating
                                            ? Theme.warning
                                            : (root.allReadyMasks
                                                ? Theme.accent
                                                : (WallpaperMaskService.lastError !== "" ? Theme.danger : Theme.text)))
                                    font { pixelSize: Theme.fontSizeSubheading; bold: true; family: Theme.fontFamily }
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    visible: WallpaperMaskService.isGenerating && WallpaperMaskService.generationPercent >= 0
                                    implicitWidth: pctBadgeTxt.implicitWidth + 12
                                    implicitHeight: 20
                                    radius: 10
                                    color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.18)
                                    border.color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.40)
                                    border.width: 1

                                    Text {
                                        id: pctBadgeTxt
                                        anchors.centerIn: parent
                                        text: WallpaperMaskService.generationPercent + "%"
                                        color: Theme.warning
                                        font { pixelSize: Theme.fontSizeSmall; bold: true; family: Theme.fontFamily }
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                color: Theme.muted
                                font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
                                text: {
                                    if (LockscreenConfig.blurWallpaper) {
                                        return I18n.t("lockscreen.editor.wmask.blur_inactive", "El recorte no tiene efecto con fondo difuminado")
                                    }
                                    if (root.allTargetedVideos) {
                                        return I18n.t("config.lockscreen.mask_disabled_by_video_all", "El recorte de máscara está desactivado porque el fondo seleccionado es un video.")
                                    }
                                    if (WallpaperMaskService.isGenerating) {
                                        var bodyTxt = WallpaperMaskService.generationBody !== ""
                                            ? WallpaperMaskService.generationBody
                                            : I18n.t("lockscreen.editor.wmask.bg_proc", "Procesando en segundo plano...")
                                        var modTag = WallpaperMaskService.generationModel !== ""
                                            ? (" • " + WallpaperMaskService.generationModel)
                                            : ""
                                        return bodyTxt + modTag
                                    }
                                    if (WallpaperMaskService.lastError !== "") {
                                        return WallpaperMaskService.lastError
                                    }
                                    if (root.allReadyMasks) {
                                        return I18n.t("config.lockscreen.cutout_ready_desc", "Vista previa sincronizada por pantalla; hacé clic en una máscara para ampliarla")
                                    }
                                    return I18n.t("lockscreen.editor.wmask.regen_hint", "Hacé clic en Regenerar para procesar")
                                }
                            }
                        }

                        StyledButton {
                            visible: WallpaperMaskService.isGenerating
                            text: I18n.t("wallpaper.mask.cancel_button", "Cancelar")
                            iconSource: Theme.iconsPath + "close.svg"
                            btnColor: Theme.danger
                            onClicked: WallpaperMaskService.cancelGeneration()
                        }

                        StyledButton {
                            visible: !WallpaperMaskService.isGenerating
                            text: root.anyReadyMask
                                ? I18n.t("lockscreen.editor.wmask.regen_btn", "Regenerar")
                                : I18n.t("config.lockscreen.generate_btn", "Generar")
                            iconSource: Theme.iconsPath + "refresh.svg"
                            btnColor: Theme.accent
                            active: !LockscreenConfig.blurWallpaper && !root.allTargetedVideos && root.anyTargetedImage
                            onClicked: root.regenerateTargetMasks()
                        }
                    }

                    // Barra de progreso sincronizada (porcentaje real 0-100% o indeterminada inicial)
                    Item {
                        visible: WallpaperMaskService.isGenerating
                        Layout.fillWidth: true
                        implicitHeight: WallpaperMaskService.generationPercent >= 0 ? 18 : 6

                        NotificationProgressBar {
                            anchors.fill: parent
                            visible: WallpaperMaskService.generationPercent >= 0
                            progressValue: WallpaperMaskService.generationPercent
                            rowHeight: 18
                            barHeight: 6
                            barRadius: 3
                            labelPixelSize: Theme.fontSizeSmall
                        }

                        Rectangle {
                            anchors.fill: parent
                            visible: WallpaperMaskService.generationPercent < 0
                            radius: 3
                            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                            clip: true

                            Rectangle {
                                id: settingsIndetBar
                                height: parent.height
                                width: Math.round(parent.width * 0.35)
                                radius: 3
                                color: Theme.warning

                                SequentialAnimation on x {
                                    running: WallpaperMaskService.isGenerating && WallpaperMaskService.generationPercent < 0 && root.visible && (root.Window.window ? root.Window.window.visible : false) && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    loops: Animation.Infinite
                                    NumberAnimation { from: -settingsIndetBar.width; to: settingsIndetBar.parent ? settingsIndetBar.parent.width : 400; duration: 1200; easing.type: Easing.InOutQuad }
                                }
                            }
                        }
                    }

                    // Todas las perspectivas / monitores conectados
                    GridLayout {
                        Layout.fillWidth: true
                        columns: root.monitorEntries.length > 1 ? 2 : 1
                        columnSpacing: 10
                        rowSpacing: 10

                        Repeater {
                            model: root.monitorEntries

                            delegate: Item {
                                id: previewTile
                                required property var modelData
                                readonly property bool hasMask: modelData.maskPath !== ""
                                readonly property bool isVideoTile: !!modelData.isVideo
                                readonly property bool isThisGenerating: !isVideoTile && WallpaperMaskService.isGenerating && WallpaperMaskService.generationImage !== "" && WallpaperMaskService.cleanPath(WallpaperMaskService.generationImage) === modelData.wallpaperPath

                                opacity: previewTile.isVideoTile ? 0.60 : 1.0
                                Layout.fillWidth: true
                                Layout.preferredHeight: root.monitorEntries.length > 1 ? 172 : 204

                                HoverHandler { id: tileHov }

                                ClippingRectangle {
                                    anchors.fill: parent
                                    anchors.margins: 1
                                    radius: 8
                                    color: "#16161a"
                                    clip: true

                                    CheckerboardCanvas {
                                        anchors.fill: parent
                                        renderTarget: Canvas.FramebufferObject
                                        cellSize: 10
                                        lightColor: "#18181e"
                                        darkColor: "#22222a"
                                    }

                                    Image {
                                        anchors {
                                            fill: parent
                                            topMargin: 6
                                            leftMargin: 6
                                            rightMargin: 6
                                            bottomMargin: 32
                                        }
                                        visible: previewTile.hasMask
                                        source: previewTile.hasMask ? ("file://" + previewTile.modelData.maskPath) : ""
                                        sourceSize: Qt.size(Math.max(1, width), Math.max(1, height))
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                        asynchronous: true
                                        cache: false
                                    }

                                    // Estado sin máscara (pendiente o generando este monitor)
                                    ColumnLayout {
                                        anchors.centerIn: parent
                                        anchors.verticalCenterOffset: -12
                                        visible: !previewTile.hasMask
                                        spacing: 6

                                        Image {
                                            Layout.alignment: Qt.AlignHCenter
                                            width: 24; height: 24
                                            source: Theme.iconsPath + (previewTile.isVideoTile ? "videocam.svg" : "wallpaper.svg")
                                            sourceSize: Qt.size(24, 24)
                                            layer.enabled: true
                                            layer.effect: MultiEffect {
                                                colorization: 1.0
                                                colorizationColor: (previewTile.isVideoTile || previewTile.isThisGenerating) ? Theme.warning : Theme.muted
                                            }
                                        }

                                        Text {
                                            Layout.alignment: Qt.AlignHCenter
                                            text: previewTile.isVideoTile
                                                ? I18n.t("config.lockscreen.mask_disabled_video_tile", "Desactivada por video")
                                                : previewTile.isThisGenerating
                                                    ? (WallpaperMaskService.generationPercent >= 0
                                                        ? (I18n.t("lockscreen.editor.wmask.generating", "Generando máscara con IA...") + " " + WallpaperMaskService.generationPercent + "%")
                                                        : I18n.t("lockscreen.editor.wmask.generating", "Generando máscara con IA..."))
                                                    : I18n.t("lockscreen.editor.wmask.pending", "Máscara pendiente")
                                            color: (previewTile.isVideoTile || previewTile.isThisGenerating) ? Theme.warning : Theme.muted
                                            font { pixelSize: Theme.fontSizeSmall; bold: true; family: Theme.fontFamily }
                                        }

                                        SettingsActionButton {
                                            visible: !previewTile.isVideoTile && !previewTile.isThisGenerating && !LockscreenConfig.blurWallpaper && previewTile.modelData.wallpaperPath !== "" && !WallpaperMaskService.isGenerating
                                            Layout.alignment: Qt.AlignHCenter
                                            implicitHeight: 26
                                            fontSize: Theme.fontSizeSmall
                                            horizontalPadding: 14
                                            text: I18n.t("config.lockscreen.generate_btn", "Generar")
                                            btnColor: Theme.accent
                                            onClicked: root.generateEntryMask(previewTile.modelData)
                                        }
                                    }

                                    // Scrim hover
                                    Rectangle {
                                        anchors.fill: parent
                                        color: Qt.rgba(0, 0, 0, (tileHov.hovered && previewTile.hasMask) ? 0.30 : 0.0)
                                        Behavior on color {
                                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                            ColorAnimation { duration: 150 }
                                        }
                                    }

                                    // Píldora inferior de monitor + modelo + acción ampliar
                                    Rectangle {
                                        anchors.bottom: parent.bottom
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        height: 28
                                        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.90)

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 6

                                            Image {
                                                width: 13; height: 13
                                                source: Theme.iconsPath + "monitor.svg"
                                                sourceSize: Qt.size(13, 13)
                                                Layout.alignment: Qt.AlignVCenter
                                                layer.enabled: true
                                                layer.effect: MultiEffect {
                                                    colorization: 1.0
                                                    colorizationColor: previewTile.hasMask ? Theme.accent : Theme.muted
                                                }
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                elide: Text.ElideRight
                                                text: {
                                                    var monLbl = previewTile.modelData.screenName !== ""
                                                        ? previewTile.modelData.screenName
                                                        : I18n.t("lockscreen.editor.wmask.preview", "Vista previa")
                                                    if (previewTile.isVideoTile) {
                                                        return monLbl + " • " + I18n.t("config.lockscreen.mask_disabled_video_tile", "Desactivada por video")
                                                    }
                                                    var modeLbl = previewTile.modelData.invertMask
                                                        ? I18n.t("lockscreen.widgets.mask_badge_inverted", "Fondo Invertido")
                                                        : I18n.t("lockscreen.widgets.mask_badge_subject", "Sujeto")
                                                    return monLbl + " • " + modeLbl + " • " + previewTile.modelData.effectiveModel
                                                }
                                                color: tileHov.hovered && previewTile.hasMask ? Theme.text : Theme.muted
                                                font { pixelSize: Theme.fontSizeSmall; bold: true; family: Theme.fontFamily }
                                            }

                                            RowLayout {
                                                visible: previewTile.hasMask
                                                spacing: 4
                                                Layout.alignment: Qt.AlignVCenter

                                                Image {
                                                    width: 12; height: 12
                                                    source: Theme.iconsPath + "search.svg"
                                                    sourceSize: Qt.size(12, 12)
                                                    layer.enabled: true
                                                    layer.effect: MultiEffect {
                                                        colorization: 1.0
                                                        colorizationColor: tileHov.hovered ? Theme.accent : Theme.muted
                                                    }
                                                }

                                                Text {
                                                    visible: tileHov.hovered
                                                    text: I18n.t("config.lockscreen.enlarge_btn", "Ampliar")
                                                    color: Theme.accent
                                                    font { pixelSize: Theme.fontSizeSmall; bold: true; family: Theme.fontFamily }
                                                }
                                            }
                                        }
                                    }
                                }

                                // Borde redondeado nítido sobre el recorte
                                Rectangle {
                                    z: 5
                                    anchors.fill: parent
                                    radius: 9
                                    color: "transparent"
                                    border.color: tileHov.hovered && previewTile.hasMask
                                        ? Theme.accent
                                        : (previewTile.isThisGenerating ? Theme.warning : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12))
                                    border.width: (tileHov.hovered && previewTile.hasMask) || previewTile.isThisGenerating ? 1.5 : 1

                                    Behavior on border.color {
                                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                        ColorAnimation { duration: 150 }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    enabled: previewTile.hasMask
                                    cursorShape: previewTile.hasMask ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: root.openMaskLightbox(previewTile.modelData, previewTile)
                                }
                            }
                        }
                    }
                }
            }

            // Selector único de Modelo de IA (izquierda) + Selector de Monitor destino (derecha si hay >1)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: I18n.t("lockscreen.editor.wmask.ai_model", "Modelo de Inteligencia Artificial")
                    color: Theme.text
                    font { pixelSize: Theme.fontSizeSubheading; bold: true; family: Theme.fontFamily }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    // Columna izquierda: Lista única de modelos
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignTop
                        spacing: 6
                        enabled: !LockscreenConfig.blurWallpaper && !root.allTargetedVideos
                        opacity: enabled ? 1.0 : 0.48

                        Repeater {
                            model: root.aiModelCatalog

                            delegate: Rectangle {
                                id: settingsModelCard
                                required property var modelData
                                readonly property bool isSelected: root.isModelSelectedForTarget(modelData.id)
                                readonly property var activeOnScreens: root.effectiveMaskTarget === "all" && root.monitorEntries.length > 1 ? root.screensUsingModel(modelData.id) : []
                                readonly property bool isPartialActive: !isSelected && activeOnScreens.length > 0
                                readonly property bool isCached: root.isModelCachedForTarget(modelData.id)

                                Layout.fillWidth: true
                                implicitHeight: 54
                                radius: 10
                                color: isSelected
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.16)
                                    : (mCardHov.hovered
                                        ? Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.25)
                                        : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.12))
                                border.color: isSelected
                                    ? Theme.accent
                                    : (isPartialActive
                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42)
                                        : (mCardHov.hovered
                                            ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14)
                                            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)))
                                border.width: 1

                                Behavior on color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 140 }
                                }
                                Behavior on border.color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 140 }
                                }

                                HoverHandler { id: mCardHov }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    spacing: 10

                                    RadioIndicator {
                                        Layout.alignment: Qt.AlignVCenter
                                        checked: settingsModelCard.isSelected
                                        indeterminate: settingsModelCard.isPartialActive
                                        hovered: mCardHov.hovered
                                        pressed: mCardMA.pressed
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.alignment: Qt.AlignVCenter
                                        spacing: 2

                                        Text {
                                            text: settingsModelCard.modelData.label
                                            color: settingsModelCard.isSelected ? Theme.accent : Theme.text
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                            font { pixelSize: Theme.fontSizeBody; bold: true; family: Theme.fontFamily }
                                        }

                                        Text {
                                            text: settingsModelCard.modelData.sub
                                            color: Theme.muted
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                            font { pixelSize: Theme.fontSizeSmall; family: Theme.fontFamily }
                                        }
                                    }

                                    RowLayout {
                                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                        spacing: 6

                                        Rectangle {
                                            visible: settingsModelCard.isPartialActive
                                            implicitWidth: partialTxt.implicitWidth + 10
                                            implicitHeight: 20
                                            radius: 10
                                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
                                            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                                            border.width: 1

                                            Text {
                                                id: partialTxt
                                                anchors.centerIn: parent
                                                text: settingsModelCard.activeOnScreens.join(", ")
                                                color: Theme.accent
                                                font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                                            }
                                        }

                                        Rectangle {
                                            visible: settingsModelCard.isCached
                                            implicitWidth: cachedBadgeTxt.implicitWidth + 10
                                            implicitHeight: 20
                                            radius: 10
                                            color: Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.15)
                                            border.color: Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.35)
                                            border.width: 1

                                            Text {
                                                id: cachedBadgeTxt
                                                anchors.centerIn: parent
                                                text: I18n.t("config.lockscreen.cached_badge", "✓ En caché")
                                                color: Theme.success
                                                font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                                            }
                                        }
                                    }
                                }

                                MouseArea {
                                    id: mCardMA
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.applyAiModelToTarget(settingsModelCard.modelData.id)
                                }
                            }
                        }
                    }

                    // Columna derecha: Selector de monitor al lado de la lista de modelos
                    Rectangle {
                        visible: root.monitorEntries.length > 1
                        Layout.preferredWidth: 225
                        Layout.alignment: Qt.AlignTop
                        implicitHeight: monScopeCol.implicitHeight + 20
                        radius: 10
                        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.12)
                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                        border.width: 1

                        ColumnLayout {
                            id: monScopeCol
                            anchors {
                                top: parent.top
                                left: parent.left
                                right: parent.right
                                margins: 10
                            }
                            spacing: 6

                            Text {
                                text: I18n.t("config.lockscreen.target_monitor_label", "Aplicar modelo en")
                                color: Theme.muted
                                font { pixelSize: Theme.fontSizeSmall; bold: true; family: Theme.fontFamily }
                                Layout.fillWidth: true
                            }

                            // Opción: Todas las pantallas
                            Rectangle {
                                id: allTargetsCard
                                readonly property bool isCur: root.effectiveMaskTarget === "all"
                                Layout.fillWidth: true
                                implicitHeight: 40
                                radius: 8
                                color: isCur
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                                    : (allTargetHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07) : "transparent")
                                border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                border.width: 1

                                HoverHandler { id: allTargetHov }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 8

                                    Image {
                                        width: 14; height: 14
                                        source: Theme.iconsPath + "monitor.svg"
                                        sourceSize: Qt.size(14, 14)
                                        layer.enabled: true
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: allTargetsCard.isCur ? Theme.accent : Theme.muted
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: I18n.t("config.wallpaper.all_monitors", "Todas las pantallas")
                                        color: allTargetsCard.isCur ? Theme.accent : Theme.text
                                        elide: Text.ElideRight
                                        font { pixelSize: Theme.fontSizeBodySecondary; bold: allTargetsCard.isCur; family: Theme.fontFamily }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.selectedMaskTarget = "all"
                                }
                            }

                            // Opciones por cada monitor conectado
                            Repeater {
                                model: root.monitorEntries

                                delegate: Rectangle {
                                    id: monTargetCard
                                    required property var modelData
                                    readonly property bool isCur: root.effectiveMaskTarget === modelData.screenName

                                    Layout.fillWidth: true
                                    implicitHeight: 48
                                    radius: 8
                                    color: isCur
                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                                        : (monTargetHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07) : "transparent")
                                    border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                    border.width: 1

                                    HoverHandler { id: monTargetHov }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: 8

                                        Image {
                                            width: 14; height: 14
                                            source: Theme.iconsPath + "monitor.svg"
                                            sourceSize: Qt.size(14, 14)
                                            Layout.alignment: Qt.AlignVCenter
                                            layer.enabled: true
                                            layer.effect: MultiEffect {
                                                colorization: 1.0
                                                colorizationColor: monTargetCard.isCur ? Theme.accent : Theme.muted
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            Layout.alignment: Qt.AlignVCenter
                                            spacing: 1

                                            Text {
                                                Layout.fillWidth: true
                                                text: monTargetCard.modelData.screenName
                                                color: monTargetCard.isCur ? Theme.accent : Theme.text
                                                elide: Text.ElideRight
                                                font { pixelSize: Theme.fontSizeBodySecondary; bold: true; family: Theme.fontFamily }
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: monTargetCard.modelData.isVideo
                                                    ? I18n.t("config.lockscreen.mask_disabled_video_tile", "Desactivada por video")
                                                    : monTargetCard.modelData.effectiveModel
                                                color: monTargetCard.modelData.isVideo ? Theme.warning : Theme.muted
                                                elide: Text.ElideRight
                                                font { pixelSize: 10; family: Theme.fontFamily }
                                            }
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.selectedMaskTarget = monTargetCard.modelData.screenName
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Sección 3: Presets del Lockscreen
            SettingsHeader {
                topSpacing: 12; bottomSpacing: 6; titlePixelSize: Theme.fontSizeBodySecondary
                title: I18n.t("config.lockscreen.presets_header", "Presets del Lockscreen")
            }

            Text {
                text: I18n.t("config.lockscreen.presets_desc", "Administra, edita y aplica configuraciones guardadas")
                color: Theme.muted
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                font {
                    pixelSize: Theme.fontSizeBodySecondary
                    family: Theme.fontFamily
                }
            }

            // Indicador de Preset Activo y Reversión a Default
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 48
                radius: 8
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.15)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 10

                    Text {
                        text: I18n.t("config.lockscreen.active_preset_label", "Preset en uso:")
                        color: Theme.muted
                        font {
                            pixelSize: Theme.fontSizeBodySecondary
                            family: Theme.fontFamily
                        }
                    }

                    Rectangle {
                        implicitWidth: curBadgeTxt.implicitWidth + 14
                        implicitHeight: 22
                        radius: 11
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                        border.width: 1

                        Text {
                            id: curBadgeTxt
                            anchors.centerIn: parent
                            text: LockscreenConfig.getPresetDisplayName(LockscreenConfig.activePreset) + " (" + I18n.t("config.lockscreen.active_badge", "✓ Activo") + ")"
                            color: Theme.accent
                            font {
                                pixelSize: Theme.fontSizeSmall
                                bold: true
                                family: Theme.fontFamily
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }
                }
            }

            // Presets Predeterminados (Built-in Templates)
            SettingsHeader {
                topSpacing: 6; bottomSpacing: 2; titlePixelSize: Theme.fontSizeSmall
                title: I18n.t("lockscreen.editor.presets_ui.builtin_section", "Presets Predeterminados")
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Repeater {
                    model: LockscreenConfig.builtinPresets

                    delegate: Rectangle {
                        id: brow
                        readonly property string presetName: modelData
                        readonly property bool isActive: LockscreenConfig.activePreset === presetName

                        Layout.fillWidth: true
                        implicitHeight: 50
                        radius: 8
                        color: browHov.hovered
                            ? Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.25)
                            : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.12)
                        border.color: brow.isActive
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                            : (browHov.hovered
                                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06))
                        border.width: 1

                        HoverHandler { id: browHov }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 12

                            RowLayout {
                                Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
                                spacing: 10

                                Text {
                                    text: LockscreenConfig.getBuiltinDisplayName(brow.presetName)
                                    color: brow.isActive ? Theme.accent : Theme.text
                                    font {
                                        pixelSize: Theme.fontSizeSubheading
                                        bold: true
                                        family: Theme.fontFamily
                                    }
                                }

                                Rectangle {
                                    visible: brow.isActive
                                    implicitWidth: bActiveBadgeTxt.implicitWidth + 12
                                    implicitHeight: 20
                                    radius: 10
                                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                                    border.width: 1

                                    Text {
                                        id: bActiveBadgeTxt
                                        anchors.centerIn: parent
                                        text: I18n.t("config.lockscreen.active_badge", "✓ Activo")
                                        color: Theme.accent
                                        font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true }

                            RowLayout {
                                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                spacing: 8

                                StyledButton {
                                    visible: !brow.isActive
                                    text: I18n.t("config.lockscreen.apply_preset", "Aplicar")
                                    btnColor: Theme.accent
                                    onClicked: LockscreenConfig.applyPreset(brow.presetName)
                                }

                                IconButton {
                                    iconSource: Theme.iconsPath + "content-copy.svg"
                                    iconColor: Theme.text
                                    tooltipText: I18n.t("lockscreen.editor.presets_ui.clone_editable_btn", "Guardar copia editable")
                                    onClicked: LockscreenConfig.cloneBuiltinPreset(brow.presetName, true)
                                }

                                IconButton {
                                    iconSource: Theme.iconsPath + "edit.svg"
                                    iconColor: Theme.text
                                    tooltipText: I18n.t("config.lockscreen.edit_preset_tip", "Editar preset en lockscreen editor")
                                    onClicked: {
                                        var qmlImport = (Quickshell.env("HOME") || "") + "/.config/quickshell:" + (Quickshell.env("HOME") || "") + "/.config"
                                        Quickshell.execDetached([
                                            "env",
                                            "-u", "QS_CONFIG_NAME",
                                            "QS_LOCK_EDIT=1",
                                            "QS_LOCK_PRESET=" + brow.presetName,
                                            "QML_IMPORT_PATH=" + qmlImport,
                                            "qs",
                                            "-p",
                                            Quickshell.shellDir.toString().replace("file://", "") + "/modules/lockscreen/shell.qml"
                                        ])
                                    }
                                }
                            }
                        }
                    }
                }
            }

            SettingsHeader {
                topSpacing: 6; bottomSpacing: 2; titlePixelSize: Theme.fontSizeSmall
                title: I18n.t("lockscreen.editor.presets_ui.saved_section", "Presets Guardados")
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    visible: LockscreenConfig.availablePresets.length === 0
                    text: I18n.t("config.lockscreen.no_custom_presets", "No hay presets personalizados guardados")
                    color: Theme.muted
                    font {
                        pixelSize: Theme.fontSizeBodySecondary
                        family: Theme.fontFamily
                    }
                    Layout.topMargin: 4
                    Layout.bottomMargin: 4
                }

                Repeater {
                    model: LockscreenConfig.availablePresets

                    delegate: Rectangle {
                        id: prow
                        readonly property string presetName: modelData
                        readonly property bool isActive: LockscreenConfig.activePreset === presetName
                        readonly property bool isBuiltin: LockscreenConfig.isBuiltinPreset(presetName)
                        visible: !isBuiltin

                        Layout.fillWidth: true
                        implicitHeight: 52
                        radius: 8
                        color: prowHov.hovered
                            ? Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.25)
                            : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.12)
                        border.color: prow.isActive
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                            : (prowHov.hovered
                                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06))
                        border.width: 1

                        Behavior on color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 150 }
                        }
                        Behavior on border.color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 150 }
                        }

                        HoverHandler { id: prowHov }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 12

                            // GRUPO IZQUIERDO: Nombre + Flags (Anclados a la izquierda)
                            RowLayout {
                                Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
                                spacing: 10

                                // Nombre del preset
                                Text {
                                    text: prow.presetName
                                    color: prow.isActive ? Theme.accent : Theme.text
                                    font {
                                        pixelSize: Theme.fontSizeSubheading
                                        bold: true
                                        family: Theme.fontFamily
                                    }
                                }

                                // Badge de Activo
                                Rectangle {
                                    visible: prow.isActive
                                    implicitWidth: activeBadgeTxt.implicitWidth + 12
                                    implicitHeight: 20
                                    radius: 10
                                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                                    border.width: 1

                                    Text {
                                        id: activeBadgeTxt
                                        anchors.centerIn: parent
                                        text: I18n.t("config.lockscreen.active_badge", "✓ Activo")
                                        color: Theme.accent
                                        font {
                                            pixelSize: 10
                                            bold: true
                                            family: Theme.fontFamily
                                        }
                                    }
                                }
                            }

                            // Espaciador expansivo central
                            Item {
                                Layout.fillWidth: true
                            }

                            // GRUPO DERECHO: Botones (Anclados a la derecha)
                            RowLayout {
                                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                spacing: 8

                                // Botón "Aplicar" (solo visible si no está activo)
                                StyledButton {
                                    visible: !prow.isActive
                                    text: I18n.t("config.lockscreen.apply_preset", "Aplicar")
                                    btnColor: Theme.accent
                                    onClicked: LockscreenConfig.applyPreset(prow.presetName)
                                }

                                // Botón "Editar" (abre el editor con QS_LOCK_EDIT=1 QS_LOCK_PRESET=<name>)
                                IconButton {
                                    iconSource: Theme.iconsPath + "edit.svg"
                                    iconColor: Theme.text
                                    tooltipText: I18n.t("config.lockscreen.edit_preset_tip", "Editar preset en lockscreen editor")
                                    onClicked: {
                                        var qmlImport = (Quickshell.env("HOME") || "") + "/.config/quickshell:" + (Quickshell.env("HOME") || "") + "/.config"
                                        Quickshell.execDetached([
                                            "env",
                                            "-u", "QS_CONFIG_NAME",
                                            "QS_LOCK_EDIT=1",
                                            "QS_LOCK_PRESET=" + prow.presetName,
                                            "QML_IMPORT_PATH=" + qmlImport,
                                            "qs",
                                            "-p",
                                            Quickshell.shellDir.toString().replace("file://", "") + "/modules/lockscreen/shell.qml"
                                        ])
                                    }
                                }

                                // Botón "Borrar" (visible solo si no es un preset base integrado)
                                IconButton {
                                    visible: !prow.isBuiltin
                                    iconSource: Theme.iconsPath + "delete.svg"
                                    iconColor: Theme.danger
                                    tooltipText: I18n.t("config.lockscreen.delete_preset_tip", "Eliminar preset")
                                    onClicked: {
                                        LockscreenConfig.deletePreset(prow.presetName)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Modal Lightbox para previsualización ampliada del recorte
    MorphModalShell {
        id: maskLightboxShell
        maxModalWidth: 820
        maxModalHeight: 580
        originOverlayEnabled: false
        originIconName: "search.svg"
        onClosed: {
            root.lightboxUrl = ""
            root.lightboxTitle = ""
        }

        ClippingRectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: 15
            color: "transparent"
            clip: true

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                // Barra Superior del Lightbox
                Rectangle {
                    Layout.fillWidth: true
                    height: 52
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.max(0, Theme.surface.hsvValue - 0.02), 0.72)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 12
                        spacing: 12

                        RowLayout {
                            spacing: 10
                            Layout.fillWidth: true

                            Image {
                                width: 16; height: 16
                                source: Theme.iconsPath + "search.svg"
                                sourceSize: Qt.size(16, 16)
                                Layout.alignment: Qt.AlignVCenter
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: Theme.accent
                                }
                            }

                            ColumnLayout {
                                spacing: 1
                                Layout.fillWidth: true

                                Text {
                                    text: I18n.t("lockscreen.editor.lightbox.title", "Previsualización Detallada del Recorte")
                                    color: Theme.text
                                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSubheading; bold: true }
                                }

                                Text {
                                    text: root.lightboxTitle !== "" ? root.lightboxTitle : I18n.t("lockscreen.editor.lightbox.depth_mask", "Máscara de profundidad")
                                    color: Theme.muted
                                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall }
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }
                        }

                        RowLayout {
                            spacing: 4

                            Text {
                                text: I18n.t("lockscreen.editor.lightbox.bg_label", "Fondo:")
                                color: Theme.muted
                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall }
                                Layout.rightMargin: 4
                            }

                            Repeater {
                                model: [
                                    { id: "checker", label: I18n.t("lockscreen.editor.lightbox.checker", "Tablero") },
                                    { id: "dark", label: I18n.t("lockscreen.editor.lightbox.dark", "Oscuro") },
                                    { id: "light", label: I18n.t("lockscreen.editor.lightbox.light", "Claro") }
                                ]

                                delegate: Rectangle {
                                    id: lbBgBtn
                                    required property var modelData
                                    readonly property bool isAct: root.lightboxBgMode === modelData.id
                                    implicitWidth: lbBgTxt.implicitWidth + 16
                                    height: 26
                                    radius: 6
                                    color: isAct
                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                                        : (lbBgHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08) : "transparent")
                                    border.color: isAct ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                                    border.width: 1

                                    HoverHandler { id: lbBgHov }

                                    Text {
                                        id: lbBgTxt
                                        anchors.centerIn: parent
                                        text: lbBgBtn.modelData.label
                                        color: lbBgBtn.isAct ? Theme.accent : Theme.text
                                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall; bold: lbBgBtn.isAct }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.lightboxBgMode = lbBgBtn.modelData.id
                                    }
                                }
                            }
                        }

                        IconButton {
                            iconSource: Theme.iconsPath + "close.svg"
                            iconColor: Theme.muted
                            implicitWidth: 30
                            implicitHeight: 30
                            iconSize: 14
                            onClicked: maskLightboxShell.close()
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                }

                // Área Central de Imagen
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    Rectangle {
                        anchors.fill: parent
                        visible: root.lightboxBgMode === "dark"
                        color: "#111114"
                    }

                    Rectangle {
                        anchors.fill: parent
                        visible: root.lightboxBgMode === "light"
                        color: "#f2f2f6"
                    }

                    CheckerboardCanvas {
                        anchors.fill: parent
                        visible: root.lightboxBgMode === "checker"
                        renderTarget: Canvas.FramebufferObject
                        cellSize: 16
                        lightColor: "#1c1c22"
                        darkColor: "#282832"
                    }

                    Image {
                        id: settingsLightboxImg
                        anchors.fill: parent
                        anchors.margins: 16
                        source: root.lightboxUrl
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        asynchronous: true
                        cache: false
                        sourceSize: Qt.size(1280, 720)
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                }

                // Pie del Lightbox
                Rectangle {
                    Layout.fillWidth: true
                    height: 34
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.max(0, Theme.surface.hsvValue - 0.02), 0.72)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16

                        Text {
                            text: (settingsLightboxImg.status === Image.Ready && settingsLightboxImg.implicitWidth > 0)
                                ? (settingsLightboxImg.implicitWidth + " × " + settingsLightboxImg.implicitHeight + " px")
                                : I18n.t("lockscreen.editor.lightbox.loading", "Cargando recorte...")
                            color: Theme.accent
                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall; bold: true }
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: I18n.t("lockscreen.editor.lightbox.close_hint", "Hacé clic fuera o presioná Esc para cerrar")
                            color: Theme.muted
                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall }
                        }
                    }
                }
            }
        }
    }
}
