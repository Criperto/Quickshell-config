// ConfigApp.qml — Ventana de configuración centralizada.
//
// Patrón:
//   • Scope con IpcHandler (target "configApp": toggle/open/close/select).
//   • LazyLoader: la FloatingWindow vive solo cuando ConfigAppState.visible.
//   • Layout: header de usuario arriba del sidebar (260px) + content panel.
//   • Estética: levantada de Designs/kitchen-sink.qml (Theme pywal, mismo
//     radius/padding/colores). Sin hardcoding visual nuevo.

import "."

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Widgets
import quickshell 1.0

Scope {
    id: root

    // ── Workspace-aware open/toggle ──────────────────────────────────────────
    // Usa Hyprland.toplevels + Hyprland.dispatch — sin Process, síncrono.
    // mismo ws + toggle → cierra. distinto ws → mueve silenciosamente y enfoca
    // al workspace actual (patrón idéntico a wallpaper_searcher y emoji_picker).

    function _normalizeAddress(rawAddr) {
        if (!rawAddr) return ""
        var s = String(rawAddr)
        return s.startsWith("0x") ? s : ("0x" + s)
    }

    function _findConfigToplevel() {
        var tls = Hyprland.toplevels?.values ?? []
        for (var i = 0; i < tls.length; i++) {
            if (tls[i].title === "qs-config") return tls[i]
        }
        return null
    }

    function _moveWindowToWorkspaceAndFocus(tl, targetWs) {
        if (!tl) return
        var ws = targetWs !== undefined ? targetWs : (Hyprland.focusedWorkspace?.id ?? -1)
        if (ws === -1) return
        var addr = _normalizeAddress(tl.address)
        if (!addr) return
        Hyprland.dispatch("hl.dsp.window.move({workspace=" + ws + ",window=\"address:" + addr + "\"})")
        Hyprland.dispatch("hl.dsp.focus({window=\"address:" + addr + "\"})")
    }

    function _focusWindow(tl) {
        if (!tl) return
        var addr = _normalizeAddress(tl.address)
        if (!addr) return
        Hyprland.dispatch("hl.dsp.focus({window=\"address:" + addr + "\"})")
    }

    // ── IPC: abre mixer (qs ipc call mixer open) ─────────────────────────
    // El IpcHandler target "mixer" está en shell.qml; delega a openMixer().
    Scope {
        id: mixerIpcScope
        property string _pendingModule: ""

        Timer {
            id: mixerReopenTimer
            interval: 290
            repeat: false
            onTriggered: {
                var mid = mixerIpcScope._pendingModule
                mixerIpcScope._pendingModule = ""
                ConfigAppState.select(mid)
            }
        }
    }

    function openMixer() {
        ConfigAppState.autoScrollTo = "apps"
        if (!ConfigAppState.visible) {
            ConfigAppState.select("audio")
            return
        }
        var curWs = Hyprland.focusedWorkspace?.id ?? -1
        var tl = root._findConfigToplevel()
        if (tl) {
            ConfigAppState.select("audio")
            var tlWs = tl.workspace?.id ?? -1
            if (tlWs !== curWs) {
                root._moveWindowToWorkspaceAndFocus(tl, curWs)
            } else {
                root._focusWindow(tl)
            }
            return
        }
        // Fallback: desync si la ventana fue cerrada externamente
        mixerIpcScope._pendingModule = "audio"
        ConfigAppState.close()
        mixerReopenTimer.restart()
    }

    IpcHandler {
        target: "configApp"

        function toggle() {
            if (!ConfigAppState.visible) {
                ConfigAppState.open()
                return
            }
            var curWs = Hyprland.focusedWorkspace?.id ?? -1
            var tl = root._findConfigToplevel()
            if (tl) {
                var tlWs = tl.workspace?.id ?? -1
                if (tlWs === curWs) {
                    ConfigAppState.close()
                    return
                }
                // Distinto workspace: mover silenciosamente y enfocar en el actual
                root._moveWindowToWorkspaceAndFocus(tl, curWs)
                return
            }
            // Ventana cerrada externamente: recrear aquí
            ConfigAppState.close()
            reopenTimer.restart()
        }

        function open() {
            if (!ConfigAppState.visible) {
                ConfigAppState.open()
                return
            }
            var curWs = Hyprland.focusedWorkspace?.id ?? -1
            var tl = root._findConfigToplevel()
            if (tl) {
                var tlWs = tl.workspace?.id ?? -1
                if (tlWs !== curWs) {
                    root._moveWindowToWorkspaceAndFocus(tl, curWs)
                } else {
                    root._focusWindow(tl)
                }
                return
            }
            // Ventana cerrada externamente: recrear aquí
            ConfigAppState.close()
            reopenTimer.restart()
        }

        function close() {
            ConfigAppState.close()
        }

        function select(moduleId: string) {
            if (!moduleId) {
                var ids = []
                var cats = ConfigRegistry.categories
                for (var i = 0; i < cats.length; i++) {
                    var mods = cats[i].modules
                    for (var j = 0; j < mods.length; j++)
                        ids.push(mods[j].id)
                }
                console.log("[configApp] módulos disponibles: " + ids.join(", "))
                return
            }
            if (!ConfigAppState.visible) {
                ConfigAppState.select(moduleId)
                return
            }
            var curWs = Hyprland.focusedWorkspace?.id ?? -1
            var tl = root._findConfigToplevel()
            if (tl) {
                ConfigAppState.select(moduleId)
                var tlWs = tl.workspace?.id ?? -1
                if (tlWs !== curWs) {
                    root._moveWindowToWorkspaceAndFocus(tl, curWs)
                } else {
                    root._focusWindow(tl)
                }
                return
            }
            root._pendingModuleId = moduleId
            ConfigAppState.close()
            reopenTimer.restart()
        }

        function selectWifi(ssid: string, requiresPassword: bool) {
            if (!ConfigAppState.visible) {
                ConfigAppState.selectWifi(ssid, requiresPassword)
                return
            }
            var curWs = Hyprland.focusedWorkspace?.id ?? -1
            var tl = root._findConfigToplevel()
            if (tl) {
                ConfigAppState.selectWifi(ssid, requiresPassword)
                var tlWs = tl.workspace?.id ?? -1
                if (tlWs !== curWs) {
                    root._moveWindowToWorkspaceAndFocus(tl, curWs)
                } else {
                    root._focusWindow(tl)
                }
                return
            }
            root._pendingWifiSsid = ssid
            root._pendingWifiRequiresPassword = requiresPassword
            ConfigAppState.close()
            reopenTimer.restart()
        }
    }

    // Linger 250ms para permitir animación de cierre (espejo OverviewApplet).
    property bool keepActive: false
    property string _pendingModuleId: ""
    property string _pendingWifiSsid: ""
    property bool   _pendingWifiRequiresPassword: false
    readonly property string searchQuery: ConfigAppState.searchQuery

    // ── Estado de navegación de submenú en el sidebar ─────────────────────
    property bool inSubmenuView: false
    property var currentModuleSections: []
    property int activeSectionIndex: 0
    property string currentSectionTitle: ""
    readonly property var currentModuleMeta: ConfigRegistry.findModule(ConfigAppState.activeModuleId) || null

    readonly property var filteredSubmenuSections: {
        var q = ConfigAppState.searchQuery.trim().toLowerCase()
        if (!inSubmenuView || q === "") return currentModuleSections
        var list = []
        for (var i = 0; i < currentModuleSections.length; i++) {
            var s = currentModuleSections[i]
            if (s.title && s.title.toLowerCase().indexOf(q) !== -1) {
                list.push(s)
            }
        }
        return list
    }

    onInSubmenuViewChanged: {
        if (!inSubmenuView) {
            root.currentSectionTitle = ""
            root.activeSectionIndex = 0
        }
    }

    function openModuleSubmenu(moduleId) {
        root.currentModuleSections = root._resolveModuleSections(moduleId)
        root.activeSectionIndex = 0
        root.currentSectionTitle = (root.currentModuleSections.length > 0) ? root.currentModuleSections[0].title : ""
        root.inSubmenuView = true
    }

    function _scrollToSection(title) {
        if (!title) return
        var cp = (loader.item && loader.item.contentPanelRef) ? loader.item.contentPanelRef : null
        if (cp && cp.scrollToSection) {
            cp.scrollToSection(title)
        }
    }

    function _resolveModuleSections(moduleId) {
        var mod = ConfigRegistry.findModule(moduleId)
        if (!mod) return []

        // 1. Si el módulo tiene schema con cabeceras explícitas
        var schema = (mod.singleton && mod.singleton.schema) ? mod.singleton.schema : (mod.schema || [])
        if (schema && schema.length > 0) {
            var list = []
            var seen = {}
            for (var i = 0; i < schema.length; i++) {
                var h = schema[i].header
                if (h && typeof h === "string" && h.trim() !== "" && !seen[h]) {
                    seen[h] = true
                    var displayTitle = I18n.t(h, h.trim())
                    if (displayTitle === displayTitle.toUpperCase() && displayTitle.length > 3) {
                        displayTitle = displayTitle.charAt(0).toUpperCase() + displayTitle.slice(1).toLowerCase()
                    }
                    list.push({ title: displayTitle, key: h.trim() })
                }
            }
            if (list.length > 0) return list
        }

        // 2. Mapas de secciones para módulos con vistas personalizadas (QML custom)
        var customMaps = {
            "recording": [
                { title: I18n.t("config.schema.header_general", "General"), key: "General" },
                { title: I18n.t("config.recording.codecs_section", "Códecs"), key: "Códecs" },
                { title: I18n.t("config.recording.fps_section", "Rendimiento y FPS"), key: "Rendimiento y FPS" },
                { title: I18n.t("config.recording.audio_devices_section", "Dispositivos de audio"), key: "Dispositivos de audio" }
            ],
            "audio": [
                { title: I18n.t("config.audio.speakers", "Altavoces"), key: "Altavoces" },
                { title: I18n.t("config.audio.microphone", "Micrófono"), key: "Micrófono" },
                { title: I18n.t("config.audio.apps", "Aplicaciones"), key: "Aplicaciones" },
                { title: I18n.t("config.audio.device_profiles", "Perfiles de dispositivo"), key: "Perfiles de dispositivo" },
                { title: I18n.t("config.audio.preferences", "Preferencias"), key: "Preferencias" }
            ],
            "lockscreen": [
                { title: I18n.t("config.lockscreen.actions_header", "Acciones rápidas"), key: "Acciones rápidas" },
                { title: I18n.t("config.lockscreen.security_header", "Seguridad y Autenticación"), key: "Seguridad y Autenticación" },
                { title: I18n.t("config.lockscreen.appearance_header", "Fondo y Apariencia"), key: "Fondo y Apariencia" },
                { title: I18n.t("config.lockscreen.presets_header", "Presets del Lockscreen"), key: "Presets del Lockscreen" }
            ],
            "wifi": [
                { title: I18n.t("config.wifi.available_networks", "Redes disponibles"), key: "Redes disponibles" },
                { title: I18n.t("config.wifi.hotspot", "Punto de acceso"), key: "Punto de acceso" }
            ],
            "bluetooth": [
                { title: I18n.t("config.bluetooth.paired_devices", "Dispositivos vinculados"), key: "Dispositivos vinculados" },
                { title: I18n.t("config.bluetooth.available_devices", "Dispositivos disponibles"), key: "Dispositivos disponibles" }
            ],
            "displays": [
                { title: I18n.t("config.displays.monitors", "Monitores"), key: "Monitores" },
                { title: I18n.t("config.displays.layout", "Disposición y Escala"), key: "Disposición y Escala" }
            ],
            "theme": [
                { title: I18n.t("config.theme.palettes", "Paletas de colores"), key: "Paletas" },
                { title: I18n.t("config.theme.options", "Opciones de color"), key: "Opciones" }
            ],
            "wallpaper": [
                { title: I18n.t("config.wallpaper.system", "Fondos del sistema"), key: "Fondos del sistema" }
            ],
            "energy": [
                { title: I18n.t("config.energy.battery", "Batería"), key: "Batería" },
                { title: I18n.t("config.energy.profiles", "Perfiles de energía"), key: "Perfiles" }
            ],
            "datetime": [
                { title: I18n.t("config.datetime.datetime", "Fecha y Hora"), key: "Fecha y Hora" },
                { title: I18n.t("config.datetime.timezone", "Zona horaria"), key: "Zona horaria" }
            ],
            "storage": [
                { title: I18n.t("config.storage.disks", "Discos"), key: "Discos" },
                { title: I18n.t("config.storage.removable", "Extraíbles"), key: "Extraíbles" }
            ],
            "shortcuts": [
                { title: I18n.t("config.shortcuts.system", "Atajos del sistema"), key: "Atajos del sistema" }
            ],
            "thispc": [
                { title: I18n.t("config.about.summary", "Resumen"), key: "Resumen" },
                { title: I18n.t("config.about.cpu", "Procesador"), key: "Procesador" },
                { title: I18n.t("config.about.ram", "Memoria RAM"), key: "Memoria RAM" },
                { title: I18n.t("config.about.disks", "Discos"), key: "Discos" },
                { title: I18n.t("config.about.graphics", "Gráficos"), key: "Gráficos" }
            ]
        }

        if (customMaps[moduleId]) {
            return customMaps[moduleId]
        }

        return []
    }

    property var _filterCache: ({})
    property string _filterRebuildKey: ""

    function _rebuildFilterCache() {
        var result = {}
        var cats = ConfigRegistry.categories
        for (var i = 0; i < cats.length; i++) {
            result[cats[i].id] = root.getFilteredModules(cats[i].modules)
        }
        root._filterRebuildKey = root.searchQuery === "" ? ":" : root.searchQuery
        root._filterCache = result
    }

    readonly property string _i18nWatch: I18n.currentLanguage
    on_I18nWatchChanged: {
        root._rebuildFilterCache()
        if (root.inSubmenuView && ConfigAppState.activeModuleId) {
            root.currentModuleSections = root._resolveModuleSections(ConfigAppState.activeModuleId)
        }
    }

    Connections {
        target: ConfigAppState
        function onSearchQueryChanged() {
            root._rebuildFilterCache()
        }
        function onActiveModuleIdChanged() {
            if (root.inSubmenuView) {
                root.currentModuleSections = root._resolveModuleSections(ConfigAppState.activeModuleId)
            }
        }
    }

    function getTranslationKeysForModule(moduleId) {
        if (moduleId === "fonts") return ["font"];
        if (moduleId === "dotfiles" || moduleId === "thispc") return ["about"];
        if (moduleId === "shortcuts") return ["shortcuts", "shortcuts_title", "shortcuts_subtitle"];
        return [moduleId];
    }

    function containsText(obj, text) {
        if (!obj) return false;
        if (typeof obj === "string") {
            return obj.toLowerCase().indexOf(text) !== -1;
        }
        if (Array.isArray(obj)) {
            for (var i = 0; i < obj.length; i++) {
                if (containsText(obj[i], text)) return true;
            }
            return false;
        }
        if (typeof obj === "object") {
            for (var key in obj) {
                if (obj.hasOwnProperty(key)) {
                    if (containsText(obj[key], text)) return true;
                }
            }
        }
        return false;
    }

    function matchModule(module, query) {
        if (!query || query.trim() === "") return true;
        var q = query.toLowerCase().trim();

        if ((module.title || "").toLowerCase().indexOf(q) !== -1) return true;
        if ((module.id || "").toLowerCase().indexOf(q) !== -1) return true;

        var transKeys = getTranslationKeysForModule(module.id);
        for (var i = 0; i < transKeys.length; i++) {
            var tKey = transKeys[i];
            if (I18n.strings && I18n.strings.config && I18n.strings.config[tKey]) {
                if (containsText(I18n.strings.config[tKey], q)) return true;
            }
            if (I18n.stringsFallback && I18n.stringsFallback.config && I18n.stringsFallback.config[tKey]) {
                if (containsText(I18n.stringsFallback.config[tKey], q)) return true;
            }
        }
        return false;
    }

    function getFilteredModules(modules) {
        var filtered = [];
        for (var i = 0; i < modules.length; i++) {
            if (matchModule(modules[i], searchQuery)) {
                filtered.push(modules[i]);
            }
        }
        return filtered;
    }

    function countVisibleModules(modules) {
        var count = 0;
        for (var i = 0; i < modules.length; i++) {
            if (matchModule(modules[i], searchQuery)) {
                count++;
            }
        }
        return count;
    }

    Timer {
        id: lingerTimer
        interval: 250
        repeat: false
        onTriggered: root.keepActive = false
    }
    // Reapertura tras cierre externo si ConfigAppState.visible quedó desincronizado.
    Timer {
        id: reopenTimer
        interval: 290
        repeat: false
        onTriggered: {
            if (root._pendingModuleId !== "") {
                var mid = root._pendingModuleId
                root._pendingModuleId = ""
                ConfigAppState.select(mid)
            } else if (root._pendingWifiSsid !== "") {
                var ssid = root._pendingWifiSsid
                var req  = root._pendingWifiRequiresPassword
                root._pendingWifiSsid = ""
                root._pendingWifiRequiresPassword = false
                ConfigAppState.selectWifi(ssid, req)
            } else {
                ConfigAppState.open()
            }
        }
    }
    Connections {
        target: ConfigAppState
        function onVisibleChanged() {
            if (ConfigAppState.visible) {
                lingerTimer.stop()
                root.keepActive = true
                root._rebuildFilterCache()
                if (ConfigAppState.activeModuleId === "storage") {
                    StorageInfo.startRemovablePolling();
                }
            } else {
                lingerTimer.restart()
                StorageInfo.stopRemovablePolling();
            }
        }
    }

    // workspaceFixTimer: corrige el workspace tras el mapeo inicial.
    // La ventana puede mapear en ws 1 durante firstboot por race condition con Hyprland.
    // Busca el toplevel "qs-config" en Hyprland.toplevels y lo mueve al workspace activo si difieren.
    // Máximo 10 ticks (1s), luego se apaga solo.
    Timer {
        id: workspaceFixTimer
        interval: 100
        repeat: true
        running: false
        property int _tries: 0
        onTriggered: {
            _tries++
            if (_tries > 10) { running = false; return }
            var curWs = Hyprland.focusedWorkspace?.id ?? -1
            if (curWs === -1) return
            var tl = root._findConfigToplevel()
            if (tl) {
                var tlWs = tl.workspace?.id ?? -1
                if (tlWs !== curWs) {
                    root._moveWindowToWorkspaceAndFocus(tl, curWs)
                }
                running = false
                return
            }
        }
    }

    LazyLoader {
        id: loader
        active: root.keepActive

        FloatingWindow {
            id: win
            title: "qs-config"

            property alias contentPanelRef: contentPanel

            readonly property var  _mon:       Hyprland.focusedMonitor
            readonly property real _monScale:  (_mon && _mon.scale > 0) ? _mon.scale : 1.0
            readonly property real _monW:      _mon ? (_mon.width / _monScale) : 1920
            readonly property real _monH:      _mon ? (_mon.height / _monScale) : 1080

            implicitWidth:  Math.min(920, Math.round(_monW * 0.92))
            implicitHeight: Math.min(620, Math.round(_monH * 0.90))
            minimumSize:    Qt.size(Math.min(700, Math.round(_monW * 0.90)), Math.min(500, Math.round(_monH * 0.85)))
            color: "transparent"
            visible: ConfigAppState.visible

            onVisibleChanged: {
                if (visible) {
                    workspaceFixTimer._tries = 0
                    workspaceFixTimer.running = true
                    rootItem.compactSidebarOpen = false
                } else {
                    if (win.activeFocusItem) {
                        win.activeFocusItem.focus = false
                    }
                    rootItem.compactSidebarOpen = false
                }
            }

            // ── Contenedor raíz ──────────────────────────────────────────
            Item {
                id: rootItem
                anchors.fill: parent
                focus: true

                readonly property bool isCompactMode: win.width < 760
                property bool compactSidebarOpen: false
                readonly property int panelRadius: (typeof HyprlandConfig !== "undefined" && HyprlandConfig.rounding >= 0) ? HyprlandConfig.rounding : 12

                onIsCompactModeChanged: {
                    if (!isCompactMode) {
                        compactSidebarOpen = false
                    }
                }

                Keys.onEscapePressed: {
                    if (rootItem.isCompactMode && rootItem.compactSidebarOpen) {
                        rootItem.compactSidebarOpen = false
                    } else if (root.inSubmenuView) {
                        root.inSubmenuView = false
                    } else {
                        ConfigAppState.close()
                    }
                }

                // ── Card background (kitchen-sink L209-222) ──────────────
                Rectangle {
                    anchors.fill: parent
                    radius: 0
                    color: Qt.hsva(Theme.surface.hsvHue,
                                   Math.min(1, Theme.surface.hsvSaturation),
                                   Math.min(1, Theme.surface.hsvValue + 0.06),
                                   GamemodeService.gamemodeActive ? 1.0 : Theme.panelOpacity)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        shadowEnabled: true; shadowColor: "#B0000000"
                        shadowBlur: 0.7; shadowVerticalOffset: 10; shadowHorizontalOffset: 0
                    }
                }

                ClippingRectangle {
                    anchors.fill: parent
                    radius: 0
                    color: "transparent"

                    // Clic fuera del sidebar para cerrarlo en modo compacto (sin oscurecer el fondo)
                    MouseArea {
                        id: compactDismissArea
                        anchors.fill: parent
                        z: 28
                        enabled: rootItem.isCompactMode && rootItem.compactSidebarOpen
                        onClicked: rootItem.compactSidebarOpen = false
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 14

                        // Spacer que reserva el ancho del sidebar en modo escritorio normal
                        Item {
                            id: sidebarSpacer
                            Layout.preferredWidth: rootItem.isCompactMode ? 0 : 260
                            Layout.fillHeight: true
                            visible: !rootItem.isCompactMode
                        }

                        // ════════════════════════════════════════════════
                        // CONTENT PANEL
                        // ════════════════════════════════════════════════
                        Rectangle {
                            id: contentPanel
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: rootItem.panelRadius
                            color: "transparent"
                            border.color: "transparent"
                            border.width: 0
                            clip: true

                            // ── Propiedades de Transición y Resaltado ──────
                            property var activeHighlights: []

                            function scrollToSection(title) {
                                if (!title) return
                                var q = title.toLowerCase().trim()
                                var targetLoader = null
                                for (var i = 0; i < modRepeater.count; i++) {
                                    var ldr = modRepeater.itemAt(i)
                                    if (ldr && ldr.isActive) {
                                        targetLoader = ldr
                                        break
                                    }
                                }
                                var curItem = (targetLoader && targetLoader.item) ? targetLoader.item : activeLoaderItem
                                if (!curItem) return

                                var matchedItem = null
                                function traverse(item) {
                                    if (!item || !item.visible || matchedItem) return

                                    var isText = (item.text !== undefined && (item.font !== undefined || item.lineCount !== undefined))
                                    if (isText && item.text !== "") {
                                        var val = item.text.toString().toLowerCase().trim()
                                        if (val === q || val.indexOf(q) !== -1) {
                                            matchedItem = item
                                            return
                                        }
                                    }

                                    if (item.item !== undefined && item.item !== null) {
                                        traverse(item.item)
                                    }
                                    if (item.contentItem !== undefined && item.contentItem !== null) {
                                        traverse(item.contentItem)
                                    }
                                    if (item.children) {
                                        for (var j = 0; j < item.children.length; j++) {
                                            traverse(item.children[j])
                                            if (matchedItem) return
                                        }
                                    }
                                }

                                traverse(curItem)

                                if (matchedItem) {
                                    function findFlickable(item) {
                                        var cur = item.parent
                                        while (cur) {
                                            if (cur.contentY !== undefined && cur.contentHeight !== undefined) {
                                                return cur
                                            }
                                            cur = cur.parent
                                        }
                                        return null
                                    }

                                    var flickable = findFlickable(matchedItem)
                                    if (flickable) {
                                        var mapped = matchedItem.mapToItem(flickable.contentItem, 0, 0)
                                        var targetY = Math.max(0, Math.min(flickable.contentHeight - flickable.height, mapped.y - 20))
                                        scrollAnimator.target = flickable
                                        scrollAnimator.from = flickable.contentY
                                        scrollAnimator.to = targetY
                                        scrollAnimator.start()
                                    }
                                }
                            }

                            readonly property var flatModules: {
                                var list = []
                                var cats = ConfigRegistry.categories
                                for (var i = 0; i < cats.length; i++) {
                                    var mods = cats[i].modules
                                    for (var j = 0; j < mods.length; j++) {
                                        list.push(mods[j])
                                    }
                                }
                                return list
                            }
                            property int preloadCount: 1
                            property Item activeLoaderItem: null

                            // ── Funciones de Resaltado y Desplazamiento ───
                            function clearHighlights() {
                                for (var i = 0; i < activeHighlights.length; i++) {
                                    if (activeHighlights[i]) {
                                        activeHighlights[i].visible = false;
                                        activeHighlights[i].destroy();
                                    }
                                }
                                activeHighlights = [];
                            }

                            function autoScrollAndHighlight(rootItem) {
                                clearHighlights();
                                if (GamemodeService.gamemodeActive) return;
                                var query = ConfigAppState.searchQuery;
                                if (!query || query.trim() === "") return;
                                var q = query.toLowerCase().trim();

                                var matchedElements = [];

                                function traverse(item) {
                                    if (!item || !item.visible) return;

                                    var isText = (item.text !== undefined && (item.font !== undefined || item.lineCount !== undefined));
                                    if (isText && item.text !== "") {
                                        var val = item.text.toString().toLowerCase();
                                        if (val.indexOf(q) !== -1) {
                                            matchedElements.push(item);
                                        }
                                    }

                                    if (item.item !== undefined && item.item !== null) {
                                        traverse(item.item);
                                    }

                                    if (item.contentItem !== undefined && item.contentItem !== null) {
                                        traverse(item.contentItem);
                                    }

                                    if (item.children) {
                                        for (var i = 0; i < item.children.length; i++) {
                                            traverse(item.children[i]);
                                        }
                                    }
                                }

                                traverse(rootItem);

                                if (matchedElements.length === 0) return;

                                var highlights = [];
                                for (var j = 0; j < matchedElements.length; j++) {
                                    var textEl = matchedElements[j];
                                    try {
                                        var qmlStr = 'import QtQuick 2.0; Rectangle { ' +
                                                     'anchors.fill: parent; ' +
                                                     'anchors.leftMargin: -4; anchors.rightMargin: -4; ' +
                                                     'anchors.topMargin: -2; anchors.bottomMargin: -2; ' +
                                                     'radius: 4; ' +
                                                     'z: -1; ' +
                                                     'color: Qt.hsva(' + Theme.accent.hsvHue + ', ' + Theme.accent.hsvSaturation + ', ' + Theme.accent.hsvValue + ', 0.30); ' +
                                                     'border.color: Qt.hsva(' + Theme.accent.hsvHue + ', ' + Theme.accent.hsvSaturation + ', ' + Theme.accent.hsvValue + ', 0.60); ' +
                                                     'border.width: 1; ' +
                                                     'opacity: 1; ' +
                                                     'SequentialAnimation on opacity { ' +
                                                     '    loops: 2; ' +
                                                     '    NumberAnimation { from: 0.2; to: 1.0; duration: 250; easing.type: Easing.InOutQuad } ' +
                                                     '    NumberAnimation { from: 1.0; to: 0.2; duration: 250; easing.type: Easing.InOutQuad } ' +
                                                     '    NumberAnimation { to: 1.0; duration: 150 } ' +
                                                     '} ' +
                                                     '}';
                                        var hlObj = Qt.createQmlObject(qmlStr, textEl, "searchHighlight");
                                        if (hlObj) {
                                            highlights.push(hlObj);
                                        }
                                    } catch(e) {
                                        console.log("[ConfigApp] Error creating highlight object:", e);
                                    }
                                }
                                contentPanel.activeHighlights = highlights;

                                var firstMatch = matchedElements[0];

                                function findFlickable(item) {
                                    var cur = item.parent;
                                    while (cur) {
                                        if (cur.contentY !== undefined && cur.contentHeight !== undefined) {
                                            return cur;
                                        }
                                        cur = cur.parent;
                                    }
                                    return null;
                                }

                                var flickable = findFlickable(firstMatch);
                                if (flickable) {
                                    var mapped = firstMatch.mapToItem(flickable.contentItem, 0, 0);
                                    var targetY = Math.max(0, Math.min(flickable.contentHeight - flickable.height, mapped.y - 20));
                                    scrollAnimator.target = flickable;
                                    scrollAnimator.from = flickable.contentY;
                                    scrollAnimator.to = targetY;
                                    scrollAnimator.start();
                                }
                            }

                            // ── Mapeo de módulo → Component ──────────────────
                            function getModuleComponent(viewName) {
                                if (viewName === "WallpaperManager") return wallpaperMgrComp;
                                if (viewName === "ThemeManager")     return themeMgrComp;
                                if (viewName === "AboutDistro")      return distroComp;
                                if (viewName === "AboutDotfiles")    return dotfilesComp;
                                if (viewName === "AboutThisPC")      return thispcComp;
                                if (viewName === "BluetoothManager") return btMgrComp;
                                if (viewName === "WifiManager")      return wifiMgrComp;
                                if (viewName === "AudioManager")     return audioMgrComp;
                                if (viewName === "DisplaysManager")  return displaysMgrComp;
                                if (viewName === "IconThemeManager") return iconThemeMgrComp;
                                if (viewName === "FontManager")      return fontMgrComp;
                                if (viewName === "EnergyManager")    return energyMgrComp;
                                if (viewName === "DateTimeManager")  return dateTimeMgrComp;
                                if (viewName === "LanguageManager")  return languageMgrComp;
                                if (viewName === "UsersManager")     return usersMgrComp;
                                if (viewName === "RecordingManager") return recordingMgrComp;
                                if (viewName === "ShortcutsManager") return shortcutsMgrComp;
                                if (viewName === "StorageManager")   return storageMgrComp;
                                if (viewName === "AppLauncherManager") return appLauncherMgrComp;
                                if (viewName === "WeatherManager")   return weatherMgrComp;
                                if (viewName === "LockscreenManager") return lockscreenMgrComp;
                                return formComp;
                            }

                            // ── Inicialización en Carga ───────────────────
                            Component.onCompleted: {
                                root._rebuildFilterCache()
                            }

                            // ── Scroll animator mantenido para autoScrollTo ──
                            NumberAnimation {
                                id: scrollAnimator
                                property: "contentY"
                                duration: 350
                                easing.type: Easing.OutCubic
                            }

                            property Item currentModuleFlickable: null

                            function updateCurrentFlickable() {
                                if (!activeLoaderItem) {
                                    currentModuleFlickable = null
                                    return
                                }
                                function findFlickable(item) {
                                    if (!item) return null
                                    if (item.contentY !== undefined && item.contentHeight !== undefined) {
                                        return item
                                    }
                                    if (item.children) {
                                        for (var i = 0; i < item.children.length; i++) {
                                            var f = findFlickable(item.children[i])
                                            if (f) return f
                                        }
                                    }
                                    return null
                                }
                                currentModuleFlickable = findFlickable(activeLoaderItem)
                            }

                            Connections {
                                target: contentPanel.currentModuleFlickable
                                enabled: contentPanel.currentModuleFlickable !== null && root.inSubmenuView && !scrollAnimator.running
                                function onContentYChanged() {
                                    contentPanel.detectActiveSectionFromScroll()
                                }
                            }

                            function detectActiveSectionFromScroll() {
                                if (!currentModuleFlickable || root.currentModuleSections.length === 0) return
                                var flick = currentModuleFlickable
                                var curY = flick.contentY
                                var sections = root.currentModuleSections
                                var bestIndex = 0

                                for (var i = 0; i < sections.length; i++) {
                                    var secKey = (sections[i].key || sections[i].title).toLowerCase().trim()
                                    var matched = null
                                    function traverse(item) {
                                        if (!item || !item.visible || matched) return
                                        var isText = (item.text !== undefined && (item.font !== undefined || item.lineCount !== undefined))
                                        if (isText && item.text !== "") {
                                            var val = item.text.toString().toLowerCase().trim()
                                            if (val === secKey || val.indexOf(secKey) !== -1) {
                                                matched = item
                                                return
                                            }
                                        }
                                        if (item.item !== undefined && item.item !== null) traverse(item.item)
                                        if (item.contentItem !== undefined && item.contentItem !== null) traverse(item.contentItem)
                                        if (item.children) {
                                            for (var c = 0; c < item.children.length; c++) {
                                                traverse(item.children[c])
                                                if (matched) return
                                            }
                                        }
                                    }
                                    traverse(activeLoaderItem)

                                    if (matched) {
                                        var mapped = matched.mapToItem(flick.contentItem, 0, 0)
                                        if (mapped.y <= curY + 80) {
                                            bestIndex = i
                                        }
                                    }
                                }

                                if (root.activeSectionIndex !== bestIndex) {
                                    root.activeSectionIndex = bestIndex
                                    if (sections[bestIndex]) {
                                        root.currentSectionTitle = sections[bestIndex].title
                                    }
                                }
                            }

                            // ── Barra Superior en Modo Compacto ──────────────
                            RowLayout {
                                id: compactHeaderBar
                                z: 20
                                visible: rootItem.isCompactMode
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.leftMargin: 12
                                anchors.topMargin: 8
                                anchors.rightMargin: 12
                                height: 34
                                spacing: 10

                                Rectangle {
                                    width: 34
                                    height: 34
                                    radius: 8
                                    color: menuBtnHover.containsMouse
                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                                        : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 0.35)
                                    border.color: menuBtnHover.containsMouse
                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                                    border.width: 1

                                    HoverHandler { id: menuBtnHover }

                                    Image {
                                        anchors.centerIn: parent
                                        width: 18
                                        height: 18
                                        sourceSize: Qt.size(18, 18)
                                        source: Theme.iconsPath + "menu.svg"
                                        layer.enabled: true
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: menuBtnHover.containsMouse ? Theme.accent : Theme.text
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            rootItem.compactSidebarOpen = !rootItem.compactSidebarOpen
                                        }
                                    }

                                    Behavior on color {
                                        ColorAnimation { duration: 120 }
                                    }
                                    Behavior on border.color {
                                        ColorAnimation { duration: 120 }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    visible: root.currentModuleMeta !== null

                                    Image {
                                        width: 16
                                        height: 16
                                        sourceSize: Qt.size(16, 16)
                                        source: root.currentModuleMeta ? (Theme.iconsPath + root.currentModuleMeta.icon) : ""
                                        layer.enabled: true
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: Theme.accent
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: root.currentModuleMeta ? root.currentModuleMeta.title : ""
                                        color: Theme.text
                                        font { pixelSize: Theme.fontSizeTitle; bold: true; family: Theme.fontFamily }
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            // ── Pool de módulos (preload progresivo) ─────────
                            Item {
                                id: wrapper
                                anchors.fill: parent
                                anchors.topMargin: rootItem.isCompactMode ? 48 : 14
                                anchors.leftMargin: 14
                                anchors.rightMargin: 14
                                anchors.bottomMargin: 14

                                Repeater {
                                    id: modRepeater
                                    model: contentPanel.flatModules

                                    Loader {
                                        id: modLoader
                                        readonly property string modId: modelData.id
                                        readonly property bool isActive: ConfigAppState.activeModuleId === modId

                                        anchors.fill: parent

                                        active: isActive
                                        visible: active
                                        opacity: isActive ? 1.0 : 0.0

                                        sourceComponent: active ? (modelData.view ? contentPanel.getModuleComponent(modelData.view) : formComp) : undefined

                                        Behavior on opacity {
                                            enabled: Theme.animationsEnabled
                                            NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                                        }

                                        onActiveChanged: {
                                            if (!active) {
                                                sourceComponent = undefined
                                                return
                                            }
                                            if (!sourceComponent) {
                                                sourceComponent = modelData.view ? contentPanel.getModuleComponent(modelData.view) : formComp
                                            }
                                        }

                                        onIsActiveChanged: {
                                            if (isActive) {
                                                contentPanel.activeLoaderItem = item
                                                contentPanel.updateCurrentFlickable()
                                                if (item) {
                                                    Qt.callLater(function() {
                                                        contentPanel.autoScrollAndHighlight(item)
                                                    })
                                                }
                                            }
                                        }

                                        onLoaded: {
                                            if (isActive && item) {
                                                contentPanel.activeLoaderItem = item
                                                contentPanel.updateCurrentFlickable()
                                                Qt.callLater(function() {
                                                    contentPanel.autoScrollAndHighlight(item)
                                                })
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ════════════════════════════════════════════════
                    // SIDEBAR BLUR (Backdrop blur en modo compacto)
                    // ════════════════════════════════════════════════
                    ClippingRectangle {
                        id: sidebarBlurBackdrop
                        z: rootItem.isCompactMode ? 29 : 0
                        width: 260
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.topMargin: 14
                        anchors.bottomMargin: 14
                        x: sidebarContainer.x
                        radius: rootItem.panelRadius
                        clip: true
                        color: Qt.hsva(Theme.surface.hsvHue,
                                       Math.min(1, Theme.surface.hsvSaturation),
                                       Math.min(1, Theme.surface.hsvValue + 0.06),
                                       1.0)
                        visible: rootItem.isCompactMode && (rootItem.compactSidebarOpen || sidebarContainer.x > -260) && HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive

                        ShaderEffectSource {
                            id: sidebarBlurSrc
                            anchors.fill: parent
                            sourceItem: contentPanel
                            sourceRect: {
                                if (!contentPanel || !rootItem.isCompactMode || contentPanel.width <= 0 || contentPanel.height <= 0) {
                                    return Qt.rect(0, 0, 1, 1)
                                }
                                return Qt.rect(0, 0, Math.round(sidebarContainer.width), Math.round(contentPanel.height))
                            }
                            live: rootItem.isCompactMode && rootItem.compactSidebarOpen && Theme.animationsEnabled && HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                            hideSource: false
                            layer.enabled: sidebarBlurBackdrop.visible
                            layer.smooth: true
                            layer.effect: MultiEffect {
                                blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                                blur: 1.0
                                blurMax: HyprlandConfig.quickshellBlurMax
                                saturation: 0.2
                            }
                        }
                    }

                    // ════════════════════════════════════════════════
                    // SIDEBAR CONTAINER (260px) - Drawer en compacto, fijado en escritorio
                    // ════════════════════════════════════════════════
                    Rectangle {
                        id: sidebarContainer
                        z: rootItem.isCompactMode ? 30 : 1
                        width: 260
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.topMargin: 14
                        anchors.bottomMargin: 14
                        x: rootItem.isCompactMode ? (rootItem.compactSidebarOpen ? 14 : -280) : 14
                        radius: rootItem.panelRadius
                        color: rootItem.isCompactMode
                            ? Qt.hsva(Theme.surface.hsvHue,
                                      Math.min(1, Theme.surface.hsvSaturation),
                                      Math.min(1, Theme.surface.hsvValue + 0.08),
                                      GamemodeService.gamemodeActive ? 1.0 : 0.40)
                            : "transparent"
                        border.color: rootItem.isCompactMode
                            ? Qt.hsva(Theme.surface.hsvHue,
                                      Math.min(1, Theme.surface.hsvSaturation),
                                      Math.min(1, Theme.surface.hsvValue + 0.18),
                                      0.4)
                            : "transparent"
                        border.width: rootItem.isCompactMode ? 1 : 0

                        Behavior on radius {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 180 }
                        }

                        Behavior on x {
                            SpringAnimation {
                                spring: 12.0
                                damping: 0.65
                                mass: 1.0
                                epsilon: 1.5
                            }
                        }
                        Behavior on color { ColorAnimation { duration: 180 } }
                        Behavior on border.color { ColorAnimation { duration: 180 } }

                        layer.enabled: rootItem.isCompactMode && rootItem.compactSidebarOpen
                        layer.effect: MultiEffect {
                            shadowEnabled: true
                            shadowColor: "#D0000000"
                            shadowBlur: 0.8
                            shadowHorizontalOffset: 8
                            shadowVerticalOffset: 4
                        }

                        // Bloquear clics vacíos hacia el fondo en modo compacto
                        MouseArea {
                            anchors.fill: parent
                            enabled: rootItem.isCompactMode && rootItem.compactSidebarOpen
                            z: -1
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 8

                            // ── 1. HEADER ROW CON TRANSICIÓN HORIZONTAL ──────────────
                            Item {
                                id: headerRowContainer
                                Layout.fillWidth: true
                                Layout.preferredHeight: 36
                                clip: true

                                // Vista Usuario (Avatar + Username)
                                RowLayout {
                                    id: userHeaderView
                                    anchors.fill: parent
                                    spacing: 10
                                    x: root.inSubmenuView ? (-parent.width - 20) : 0
                                    opacity: root.inSubmenuView ? 0.0 : 1.0
                                    visible: opacity > 0

                                    Behavior on x {
                                        SpringAnimation { spring: 12.0; damping: 0.65; mass: 1.0; epsilon: 1.5 }
                                    }
                                    Behavior on opacity {
                                        NumberAnimation { duration: 150 }
                                    }

                                    Rectangle {
                                        width: 34; height: 34; radius: 17
                                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                                        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                                        border.width: 1

                                        Text {
                                            anchors.centerIn: parent
                                            text: UserInfo.initial
                                            color: Theme.accent
                                            font { pixelSize: Theme.fontSizeTitle; bold: true; family: Theme.fontFamilyDisplay }
                                            visible: avatarImg.status !== Image.Ready
                                        }

                                        ClippingRectangle {
                                            anchors.fill: parent
                                            radius: width / 2
                                            color: "transparent"
                                            visible: avatarImg.status === Image.Ready

                                            Image {
                                                id: avatarImg
                                                anchors.fill: parent
                                                source: UserInfo.avatarPath
                                                fillMode: Image.PreserveAspectCrop
                                                cache: false
                                                asynchronous: true
                                            }
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: UserInfo.username
                                        color: Theme.text
                                        elide: Text.ElideRight
                                        font { pixelSize: Theme.fontSizeTitle; bold: true; family: Theme.fontFamily }
                                    }
                                }

                                // Vista Submenú (Botón volver + Ícono Módulo + Título + Sección Activa)
                                RowLayout {
                                    id: submenuHeaderView
                                    anchors.fill: parent
                                    spacing: 8
                                    x: root.inSubmenuView ? 0 : (parent.width + 20)
                                    opacity: root.inSubmenuView ? 1.0 : 0.0
                                    visible: opacity > 0

                                    Behavior on x {
                                        SpringAnimation { spring: 12.0; damping: 0.65; mass: 1.0; epsilon: 1.5 }
                                    }
                                    Behavior on opacity {
                                        NumberAnimation { duration: 150 }
                                    }

                                    Rectangle {
                                        width: 32; height: 32; radius: 8
                                        color: backHover.containsMouse
                                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                                            : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.05), 0.35)
                                        border.color: backHover.containsMouse
                                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.6)
                                            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                                        border.width: 1

                                        HoverHandler { id: backHover }

                                        Image {
                                            anchors.centerIn: parent
                                            width: 16; height: 16
                                            sourceSize: Qt.size(16, 16)
                                            source: Theme.iconsPath + "chevron-left.svg"
                                            layer.enabled: true
                                            layer.effect: MultiEffect {
                                                colorization: 1.0
                                                colorizationColor: backHover.containsMouse ? Theme.accent : Theme.text
                                            }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                root.inSubmenuView = false
                                            }
                                        }

                                        Behavior on color { ColorAnimation { duration: 100 } }
                                    }

                                    Image {
                                        width: 18; height: 18
                                        sourceSize: Qt.size(18, 18)
                                        source: root.currentModuleMeta ? (Theme.iconsPath + root.currentModuleMeta.icon) : ""
                                        layer.enabled: true
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: Theme.accent
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1

                                        Text {
                                            Layout.fillWidth: true
                                            text: root.currentModuleMeta ? root.currentModuleMeta.title : ""
                                            color: Theme.text
                                            font { pixelSize: Theme.fontSizeBody; bold: true; family: Theme.fontFamily }
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: root.currentSectionTitle || I18n.t("config.sidebar.sections", "Secciones")
                                            color: Theme.accent
                                            font {
                                                pixelSize: Theme.fontSizeSmall - 1
                                                family: Theme.fontFamily
                                                bold: true
                                            }
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                            }

                            // ── 2. BARRA DE BÚSQUEDA PERMANENTE ──────────────────────
                            Rectangle {
                                id: searchBarContainer
                                Layout.fillWidth: true
                                Layout.leftMargin: 4
                                Layout.rightMargin: 4
                                Layout.topMargin: 2
                                Layout.bottomMargin: 4
                                implicitHeight: 36
                                radius: 10
                                color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                                border.color: searchInput.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                                border.width: 1

                                Behavior on border.color { ColorAnimation { duration: 150 } }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 8
                                    spacing: 8

                                    Image {
                                        Layout.preferredWidth: 14; Layout.preferredHeight: 14
                                        source: Theme.iconsPath + "search.svg"
                                        sourceSize: Qt.size(14, 14)
                                        layer.enabled: true
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: Theme.muted
                                        }
                                    }

                                    TextInput {
                                        MouseArea {
                                            anchors.fill: parent
                                            acceptedButtons: Qt.RightButton
                                            onClicked: (mouse) => {
                                                if (mouse.button === Qt.RightButton) {
                                                    sharedContextMenu.open(parent)
                                                }
                                            }
                                        }
                                        id: searchInput
                                        Layout.fillWidth: true; Layout.fillHeight: true
                                        verticalAlignment: TextInput.AlignVCenter
                                        color: Theme.text
                                        clip: true
                                        selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                                        selectedTextColor: Theme.text
                                        font { pixelSize: Theme.fontSizeBody; family: Theme.fontFamily }

                                        onTextChanged: ConfigAppState.searchQuery = text

                                        cursorDelegate: Component {
                                            Rectangle { width: 2.5; radius: 1.25; color: Theme.accent }
                                        }

                                        Text {
                                            text: root.inSubmenuView ? I18n.t("config.schema.search_section_placeholder", "Buscar subopción...") : I18n.t("config.schema.search_placeholder")
                                            color: Theme.muted
                                            opacity: 0.65
                                            visible: searchInput.text === ""
                                            font { pixelSize: Theme.fontSizeBody; family: Theme.fontFamily }
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }

                                    // Botón borrar (✕)
                                    Rectangle {
                                        visible: searchInput.text !== ""
                                        width: 18; height: 18; radius: 9
                                        color: searchClearHover.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15) : "transparent"
                                        HoverHandler { id: searchClearHover }
                                        Text {
                                            font.family: Theme.fontFamily
                                            anchors.centerIn: parent
                                            text: "✕"
                                            color: Theme.muted
                                            font.pixelSize: Theme.fontSizeSmall
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                searchInput.text = ""
                                                searchInput.forceActiveFocus()
                                            }
                                        }
                                        Behavior on color { ColorAnimation { duration: 100 } }
                                    }
                                }
                            }

                            // ── 3. SEPARADOR VISUAL ──────────────────────────────────
                            Rectangle {
                                Layout.fillWidth: true; height: 1
                                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                            }

                            // ── 4. ÁREA DE LISTAS CON SPRINGANIMATION ────────────────
                            Item {
                                id: listsArea
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true

                                // ── Vista Principal: Categorías y Módulos ────────────
                                Item {
                                    id: mainListView
                                    width: parent.width
                                    height: parent.height
                                    x: root.inSubmenuView ? (-parent.width - 24) : 0
                                    opacity: root.inSubmenuView ? 0.0 : 1.0
                                    visible: opacity > 0

                                    Behavior on x {
                                        SpringAnimation { spring: 12.0; damping: 0.65; mass: 1.0; epsilon: 1.5 }
                                    }
                                    Behavior on opacity {
                                        NumberAnimation { duration: 150 }
                                    }

                                    Flickable {
                                        id: catFlickable
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        contentHeight: catColumn.implicitHeight
                                        flickableDirection: Flickable.VerticalFlick
                                        clip: true
                                        boundsBehavior: Flickable.StopAtBounds

                                        Rectangle {
                                            id: sidebarHighlight
                                            x: 0
                                            width: parent.width - 6
                                            height: 32
                                            radius: 8
                                            z: 0
                                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                                            visible: ConfigAppState.activeModuleId !== "" && activeItem !== null && activeItem.visible
                                            property Item activeItem: null
                                            property bool animate: false
                                            y: {
                                                if (!activeItem || !activeItem.parent) return 0
                                                var py = activeItem.parent ? activeItem.parent.y : 0
                                                return activeItem.y + py
                                            }
                                            onActiveItemChanged: {
                                                if (activeItem !== null) {
                                                    Qt.callLater(function() { sidebarHighlight.animate = true })
                                                }
                                            }
                                            Behavior on y {
                                                enabled: Theme.animationsEnabled && sidebarHighlight.animate
                                                SpringAnimation { spring: 12.0; damping: 0.65; mass: 1.0; epsilon: 1.5 }
                                            }
                                        }

                                        ColumnLayout {
                                            id: catColumn
                                            width: parent.width - 6
                                            spacing: 4
                                            z: 1

                                            Repeater {
                                                model: ConfigRegistry.categories

                                                delegate: ColumnLayout {
                                                    id: catLayout
                                                    required property var modelData
                                                    Layout.fillWidth: true
                                                    spacing: 2
                                                    visible: {
                                                        var lang = I18n.currentLanguage
                                                        var cached = root._filterCache[catLayout.modelData.id]
                                                        return cached ? cached.length > 0 : root.countVisibleModules(modelData.modules) > 0
                                                    }

                                                    // Header categoría
                                                    RowLayout {
                                                        Layout.fillWidth: true
                                                        Layout.topMargin: 6
                                                        Layout.bottomMargin: 2
                                                        Layout.leftMargin: 4
                                                        spacing: 8
                                                        visible: catLayout.visible

                                                        Image {
                                                            width: 14; height: 14
                                                            sourceSize: Qt.size(14,14)
                                                            source: Theme.iconsPath + catLayout.modelData.icon
                                                            layer.enabled: true
                                                            layer.effect: MultiEffect {
                                                                colorization: 1.0
                                                                colorizationColor: Theme.accent
                                                            }
                                                        }
                                                        Text {
                                                            Layout.fillWidth: true
                                                            text: catLayout.modelData.title
                                                            color: Theme.muted
                                                            font {
                                                                pixelSize: Theme.fontSizeSmall
                                                                bold: true
                                                                family: Theme.fontFamily
                                                                capitalization: Font.AllUppercase
                                                                letterSpacing: 1.2
                                                            }
                                                        }
                                                    }

                                                    // Submódulos
                                                    Repeater {
                                                        model: {
                                                            var lang = I18n.currentLanguage
                                                            return root._filterCache[catLayout.modelData.id] || catLayout.modelData.modules
                                                        }

                                                        delegate: Rectangle {
                                                            id: modItem
                                                            required property var modelData
                                                            readonly property bool sel: ConfigAppState.activeModuleId === modelData.id

                                                            Layout.fillWidth: true
                                                            implicitHeight: 32
                                                            radius: 8
                                                            color: !modItem.sel && modHover.containsMouse
                                                                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07)
                                                                : "transparent"
                                                            Behavior on color {
                                                                enabled: Theme.animationsEnabled
                                                                ColorAnimation { duration: 80 }
                                                            }
                                                            HoverHandler { id: modHover }

                                                            onSelChanged: {
                                                                if (sel) {
                                                                    sidebarHighlight.activeItem = modItem
                                                                }
                                                            }
                                                            Component.onCompleted: {
                                                                if (sel) {
                                                                    sidebarHighlight.activeItem = modItem
                                                                }
                                                            }

                                                            RowLayout {
                                                                anchors.fill: parent
                                                                anchors.leftMargin: 18
                                                                anchors.rightMargin: 10
                                                                spacing: 8

                                                                Text {
                                                                    Layout.fillWidth: true
                                                                    text: modItem.modelData.title
                                                                    color: modItem.sel ? Theme.accent : Theme.text
                                                                    elide: Text.ElideRight
                                                                    font {
                                                                        pixelSize: Theme.fontSizeBody
                                                                        bold: modItem.sel
                                                                        family: Theme.fontFamily
                                                                    }
                                                                    Behavior on color {
                                                                        enabled: Theme.animationsEnabled
                                                                        ColorAnimation { duration: 120 }
                                                                    }
                                                                }

                                                                Image {
                                                                    width: 10; height: 10
                                                                    sourceSize: Qt.size(10,10)
                                                                    source: Theme.iconsPath + "chevron-right.svg"
                                                                    opacity: modItem.sel || modHover.containsMouse ? 0.55 : 0
                                                                    Behavior on opacity {
                                                                        enabled: Theme.animationsEnabled
                                                                        NumberAnimation { duration: 120 }
                                                                    }
                                                                    layer.enabled: true
                                                                    layer.effect: MultiEffect {
                                                                        colorization: 1.0
                                                                        colorizationColor: modItem.sel ? Theme.accent : Theme.text
                                                                    }
                                                                }
                                                            }

                                                            MouseArea {
                                                                anchors.fill: parent
                                                                cursorShape: Qt.PointingHandCursor
                                                                onClicked: {
                                                                    ConfigAppState.select(modItem.modelData.id)
                                                                    root.openModuleSubmenu(modItem.modelData.id)
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    ScrollBar {
                                        id: sidebarScrollBar
                                        anchors.left: parent.left
                                        anchors.top: parent.top
                                        anchors.bottom: parent.bottom
                                        z: 10
                                        policy: GeneralConfig.hideScrollbars ? ScrollBar.AlwaysOff : ScrollBar.AsNeeded
                                        visible: !Theme.hideScrollbars && (size < 1.0)
                                        active: catFlickable.moving || catFlickable.flicking
                                        orientation: Qt.Vertical

                                        size: catFlickable.visibleArea.heightRatio
                                        position: catFlickable.visibleArea.yPosition

                                        onPositionChanged: {
                                            if (pressed) {
                                                catFlickable.contentY = position * catFlickable.contentHeight
                                            }
                                        }

                                        contentItem: Rectangle {
                                            implicitWidth: 4; radius: 2
                                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                                        }
                                    }
                                }

                                // ── Vista Submenú: Subopciones y Scroll-Spy ───────────
                                Item {
                                    id: submenuListView
                                    width: parent.width
                                    height: parent.height
                                    x: root.inSubmenuView ? 0 : (parent.width + 24)
                                    opacity: root.inSubmenuView ? 1.0 : 0.0
                                    visible: opacity > 0

                                    Behavior on x {
                                        SpringAnimation { spring: 12.0; damping: 0.65; mass: 1.0; epsilon: 1.5 }
                                    }
                                    Behavior on opacity {
                                        NumberAnimation { duration: 150 }
                                    }

                                    Flickable {
                                        id: submenuFlickable
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        contentHeight: submenuColumn.implicitHeight
                                        flickableDirection: Flickable.VerticalFlick
                                        clip: true
                                        boundsBehavior: Flickable.StopAtBounds

                                        // Highlight deslizante para submenús sincronizado con scroll-spy
                                        Rectangle {
                                            id: submenuHighlight
                                            x: 0
                                            width: parent.width - 6
                                            height: 34
                                            radius: 8
                                            z: 0
                                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                                            visible: root.filteredSubmenuSections.length > 0 && activeItem !== null && activeItem.visible
                                            property Item activeItem: null

                                            y: {
                                                if (!activeItem) return 0
                                                return activeItem.y
                                            }

                                            Behavior on y {
                                                enabled: Theme.animationsEnabled
                                                SpringAnimation { spring: 12.0; damping: 0.65; mass: 1.0; epsilon: 1.5 }
                                            }
                                        }

                                        ColumnLayout {
                                            id: submenuColumn
                                            width: parent.width - 6
                                            spacing: 4
                                            z: 1

                                            // Si no hay secciones específicas
                                            Item {
                                                Layout.fillWidth: true
                                                implicitHeight: 60
                                                visible: root.filteredSubmenuSections.length === 0

                                                Text {
                                                    anchors.centerIn: parent
                                                    width: parent.width - 20
                                                    text: I18n.t("config.sidebar.no_sections", "Opciones en el panel principal")
                                                    color: Theme.muted
                                                    horizontalAlignment: Text.AlignHCenter
                                                    wrapMode: Text.Wrap
                                                    font { pixelSize: Theme.fontSizeSmall; family: Theme.fontFamily }
                                                }
                                            }

                                            Repeater {
                                                id: secRepeater
                                                model: root.filteredSubmenuSections

                                                delegate: Rectangle {
                                                    id: secItem
                                                    required property var modelData
                                                    required property int index
                                                    readonly property bool isCurrent: root.activeSectionIndex === index

                                                    Layout.fillWidth: true
                                                    implicitHeight: 34
                                                    radius: 8
                                                    color: !secItem.isCurrent && secHover.containsMouse
                                                        ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                                        : "transparent"

                                                    HoverHandler { id: secHover }

                                                    onIsCurrentChanged: {
                                                        if (isCurrent) {
                                                            submenuHighlight.activeItem = secItem
                                                        }
                                                    }
                                                    Component.onCompleted: {
                                                        if (isCurrent) {
                                                            submenuHighlight.activeItem = secItem
                                                        }
                                                    }

                                                    RowLayout {
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 14
                                                        anchors.rightMargin: 10
                                                        spacing: 8

                                                        Text {
                                                            Layout.fillWidth: true
                                                            text: secItem.modelData.title
                                                            color: (secItem.isCurrent || secHover.containsMouse) ? Theme.accent : Theme.text
                                                            elide: Text.ElideRight
                                                            font {
                                                                pixelSize: Theme.fontSizeBody
                                                                bold: secItem.isCurrent || secHover.containsMouse
                                                                family: Theme.fontFamily
                                                            }
                                                            Behavior on color { ColorAnimation { duration: 100 } }
                                                        }

                                                        Image {
                                                            width: 10; height: 10
                                                            sourceSize: Qt.size(10, 10)
                                                            source: Theme.iconsPath + "chevron-right.svg"
                                                            opacity: (secItem.isCurrent || secHover.containsMouse) ? 0.6 : 0.0
                                                            Behavior on opacity { NumberAnimation { duration: 100 } }
                                                            layer.enabled: true
                                                            layer.effect: MultiEffect {
                                                                colorization: 1.0
                                                                colorizationColor: Theme.accent
                                                            }
                                                        }
                                                    }

                                                    MouseArea {
                                                        anchors.fill: parent
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            root.activeSectionIndex = secItem.index
                                                            root.currentSectionTitle = secItem.modelData.title
                                                            root._scrollToSection(secItem.modelData.key || secItem.modelData.title)
                                                            if (rootItem.isCompactMode) {
                                                                rootItem.compactSidebarOpen = false
                                                            }
                                                        }
                                                    }

                                                    Behavior on color {
                                                        ColorAnimation { duration: 80 }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    ScrollBar {
                                        id: submenuScrollBar
                                        anchors.left: parent.left
                                        anchors.top: parent.top
                                        anchors.bottom: parent.bottom
                                        z: 10
                                        policy: GeneralConfig.hideScrollbars ? ScrollBar.AlwaysOff : ScrollBar.AsNeeded
                                        visible: !Theme.hideScrollbars && (size < 1.0)
                                        active: submenuFlickable.moving || submenuFlickable.flicking
                                        orientation: Qt.Vertical

                                        size: submenuFlickable.visibleArea.heightRatio
                                        position: submenuFlickable.visibleArea.yPosition

                                        onPositionChanged: {
                                            if (pressed) {
                                                submenuFlickable.contentY = position * submenuFlickable.contentHeight
                                            }
                                        }

                                        contentItem: Rectangle {
                                            implicitWidth: 4; radius: 2
                                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                                // ── Componentes para el Loader ────────────────────────────
                Component {
                    id: formComp
                    SchemaForm {
                        moduleId: parent && parent.modId !== undefined ? parent.modId : ""
                    }
                }
                Component {
                    id: wallpaperMgrComp
                    WallpaperManager {}
                }
                Component {
                    id: themeMgrComp
                    ThemeManager {}
                }
                Component {
                    id: distroComp
                    AboutDistro {}
                }
                Component {
                    id: dotfilesComp
                    AboutDotfiles {}
                }
                Component {
                    id: thispcComp
                    AboutThisPC {}
                }
                Component {
                    id: btMgrComp
                    BluetoothManager {}
                }
                Component {
                    id: wifiMgrComp
                    WifiManager {}
                }
                Component {
                    id: audioMgrComp
                    AudioManager {}
                }
                Component {
                    id: displaysMgrComp
                    DisplaysManager {}
                }
                Component {
                    id: iconThemeMgrComp
                    IconThemeManager {}
                }
                Component {
                    id: fontMgrComp
                    FontManager {}
                }
                Component {
                    id: energyMgrComp
                    EnergyManager {}
                }
                Component {
                    id: dateTimeMgrComp
                    DateTimeManager {}
                }
                Component {
                    id: languageMgrComp
                    LanguageManager {}
                }
                Component {
                    id: usersMgrComp
                    UsersManager {}
                }
                Component {
                    id: recordingMgrComp
                    RecordingManager {}
                }
                Component {
                    id: shortcutsMgrComp
                    ShortcutsManager {}
                }
                Component {
                    id: storageMgrComp
                    StorageManager {}
                }
                Component {
                    id: appLauncherMgrComp
                    AppLauncherManager {}
                }
                Component {
                    id: weatherMgrComp
                    WeatherManager {}
                }
                Component {
                    id: lockscreenMgrComp
                    LockscreenManager {}
                }
                Component {
                    id: emptyView
                    Item {
                        Text {
                            anchors.centerIn: parent
                            text: I18n.t("config.app.select_module")
                            color: Theme.muted
                            font { pixelSize: Theme.fontSizeSubheading; family: Theme.fontFamily }
                        }
                    }
                }
            }
        }
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
