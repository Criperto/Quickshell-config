// Ventana de configuración centralizada (IpcHandler "configApp" + LazyLoader).

import "."

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Widgets
import CripertoShell 1.0

Scope {
    id: root

    Component.onCompleted: ConfigAppState._hostRegistered = true
    Component.onDestruction: ConfigAppState._hostRegistered = false

    Connections {
        target: ConfigAppState
        function onRequestShow(mode, moduleId, ssid, requiresPassword) {
            root._showOrMoveWindow(mode, moduleId, ssid, requiresPassword)
        }
    }

    // Workspace-aware open/toggle
    // Usa Hyprland.toplevels + Hyprland.dispatch — sin Process, síncrono.
    // mismo ws + toggle → cierra. distinto ws → mueve silenciosamente y enfoca
    // al workspace actual (patrón idéntico a wallpaper_searcher y emoji_picker).

    function _normalizeAddress(rawAddr) {
        if (!rawAddr) return ""
        var s = String(rawAddr)
        return s.startsWith("0x") ? s : ("0x" + s)
    }

    function _findConfigToplevel() {
        var tls = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : []
        for (var i = 0; i < tls.length; i++) {
            if (tls[i].title === "qs-config") return tls[i]
        }
        return null
    }

    function _curWorkspaceId() {
        return (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id !== undefined) ? Hyprland.focusedWorkspace.id : -1
    }

    function _toplevelWorkspaceId(tl) {
        return (tl && tl.workspace && tl.workspace.id !== undefined) ? tl.workspace.id : -1
    }

    function _moveWindowToWorkspaceAndFocus(tl, targetWs) {
        if (!tl) return
        var ws = targetWs !== undefined ? targetWs : root._curWorkspaceId()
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

    function _showOrMoveWindow(mode, moduleId, ssid, reqPass) {
        if (!ConfigAppState.visible) {
            if (mode === "select") ConfigAppState.select(moduleId)
            else if (mode === "selectWifi") ConfigAppState.selectWifi(ssid, reqPass)
            else ConfigAppState.open()
            return
        }
        var curWs = root._curWorkspaceId()
        var tl = root._findConfigToplevel()
        if (tl) {
            var tlWs = root._toplevelWorkspaceId(tl)
            if (mode === "toggle" && tlWs === curWs) {
                ConfigAppState.close()
                return
            }
            if (mode === "select") ConfigAppState.select(moduleId)
            else if (mode === "selectWifi") ConfigAppState.selectWifi(ssid, reqPass)

            if (tlWs !== curWs) root._moveWindowToWorkspaceAndFocus(tl, curWs)
            else if (mode !== "toggle") root._focusWindow(tl)
            return
        }
        root._pendingModuleId = (mode === "select") ? (moduleId || "") : ""
        root._pendingWifiSsid = (mode === "selectWifi") ? (ssid || "") : ""
        root._pendingWifiRequiresPassword = (mode === "selectWifi") ? !!reqPass : false
        ConfigAppState.close()
        reopenTimer.restart()
    }

    function openMixer() {
        ConfigAppState.autoScrollTo = "apps"
        _showOrMoveWindow("select", "audio")
    }

    IpcHandler {
        target: "configApp"

        function toggle() {
            root._showOrMoveWindow("toggle")
        }

        function open() {
            root._showOrMoveWindow("open")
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
            root._showOrMoveWindow("select", moduleId)
        }

        function selectWifi(ssid: string, requiresPassword: bool) {
            root._showOrMoveWindow("selectWifi", "", ssid, requiresPassword)
        }
    }

    // Linger 250ms para permitir animación de cierre (espejo OverviewApplet).
    property bool keepActive: false
    property bool _storagePollingStarted: false
    property string _pendingModuleId: ""
    property string _pendingWifiSsid: ""
    property bool   _pendingWifiRequiresPassword: false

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
                if (loader.item) {
                    if (!loader.item.visible) {
                        loader.item.visible = Qt.binding(() => ConfigAppState.visible)
                    }
                    loader.item._rebuildFilterCache()
                }
                if (ConfigAppState.activeModuleId === "storage") {
                    root._storagePollingStarted = true;
                    StorageInfo.startRemovablePolling();
                }
            } else {
                lingerTimer.restart()
                if (root._storagePollingStarted) {
                    root._storagePollingStarted = false;
                    StorageInfo.stopRemovablePolling();
                }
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
            var curWs = root._curWorkspaceId()
            if (curWs === -1) return
            var tl = root._findConfigToplevel()
            if (tl) {
                var tlWs = root._toplevelWorkspaceId(tl)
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

            readonly property string searchQuery: ConfigAppState.searchQuery
            readonly property var currentModuleMeta: ConfigRegistry.findModule(ConfigAppState.activeModuleId) || null
            property var _filterCache: ({})
            property string _filterRebuildKey: ""

            function _rebuildFilterCache() {
                var result = {}
                var cats = ConfigRegistry.categories
                for (var i = 0; i < cats.length; i++) {
                    result[cats[i].id] = win.getFilteredModules(cats[i].modules)
                }
                win._filterRebuildKey = win.searchQuery === "" ? ":" : win.searchQuery
                win._filterCache = result
            }

            readonly property string _i18nWatch: I18n.currentLanguage
            on_I18nWatchChanged: {
                win._rebuildFilterCache()
            }

            Connections {
                target: ConfigAppState
                function onSearchQueryChanged() {
                    win._rebuildFilterCache()
                }
            }

            Connections {
                target: ConfigRegistry
                function onCategoriesChanged() {
                    win._rebuildFilterCache()
                }
            }

            Connections {
                target: BluetoothState
                function onAvailableChanged() {
                    win._rebuildFilterCache()
                    if (!BluetoothState.available && ConfigAppState.activeModuleId === "bluetooth") {
                        ConfigAppState.activeModuleId = "wifi"
                    }
                }
            }

            function getTranslationKeysForModule(moduleId) {
                if (moduleId === "fonts") return ["font"];
                if (moduleId === "dotfiles" || moduleId === "thispc") return ["about"];
                if (moduleId === "updates") return ["updates", "about"];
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

                if (module.schema && module.schema.length > 0) {
                    for (var sIdx = 0; sIdx < module.schema.length; sIdx++) {
                        var entry = module.schema[sIdx];
                        if (!entry) continue;
                        if (containsText(entry.header, q) || containsText(entry.subheader, q)
                                || containsText(entry.label, q) || containsText(entry.comment, q)
                                || containsText(entry.help, q) || containsText(entry.labels, q)) {
                            return true;
                        }
                    }
                    return false;
                }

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
                    if (ConfigAppState.visible) {
                        ConfigAppState.close()
                    }
                }
            }

            // Contenedor raíz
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
                    } else {
                        ConfigAppState.close()
                    }
                }

                // Card background
                Rectangle {
                    anchors.fill: parent
                    radius: 0
                    color: Qt.hsva(Theme.surface.hsvHue,
                                   Math.min(1, Theme.surface.hsvSaturation),
                                   Math.min(1, Theme.surface.hsvValue + 0.06),
                                   GamemodeService.gamemodeActive ? 1.0 : Theme.panelOpacity)
                    layer.enabled: !GamemodeService.gamemodeActive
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

                        // Content panel
                        Rectangle {
                            id: contentPanel
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: rootItem.panelRadius
                            color: "transparent"
                            border.color: "transparent"
                            border.width: 0
                            clip: true

                            // Propiedades de Transición y Resaltado
                            property var activeHighlights: []

                            ListModel {
                                id: flatModulesModel
                            }

                            function _syncFlatModulesModel() {
                                var desired = []
                                var desiredIds = {}
                                var cats = ConfigRegistry.categories
                                for (var i = 0; i < cats.length; i++) {
                                    var mods = cats[i].modules
                                    for (var j = 0; j < mods.length; j++) {
                                        var m = mods[j]
                                        desired.push({ "modId": m.id, "modView": m.view || "" })
                                        desiredIds[m.id] = true
                                    }
                                }
                                for (var k = flatModulesModel.count - 1; k >= 0; k--) {
                                    if (!desiredIds[flatModulesModel.get(k).modId]) {
                                        flatModulesModel.remove(k, 1)
                                    }
                                }
                                for (var d = 0; d < desired.length; d++) {
                                    var target = desired[d]
                                    var foundIdx = -1
                                    for (var cur = d; cur < flatModulesModel.count; cur++) {
                                        if (flatModulesModel.get(cur).modId === target.modId) {
                                            foundIdx = cur
                                            break
                                        }
                                    }
                                    if (foundIdx === -1) {
                                        flatModulesModel.insert(d, target)
                                    } else {
                                        if (foundIdx !== d) {
                                            flatModulesModel.move(foundIdx, d, 1)
                                        }
                                        if (flatModulesModel.get(d).modView !== target.modView) {
                                            flatModulesModel.setProperty(d, "modView", target.modView)
                                        }
                                    }
                                }
                            }

                            Connections {
                                target: ConfigRegistry
                                function onCategoriesChanged() {
                                    contentPanel._syncFlatModulesModel()
                                }
                            }

                            property Item activeLoaderItem: null

                            Component {
                                id: searchHighlightComp
                                Rectangle {
                                    anchors.fill: parent
                                    anchors.leftMargin: -4
                                    anchors.rightMargin: -4
                                    anchors.topMargin: -2
                                    anchors.bottomMargin: -2
                                    radius: 4
                                    z: -1
                                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.30)
                                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.60)
                                    border.width: 1
                                    opacity: 1
                                    SequentialAnimation on opacity {
                                        running: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                        loops: 2
                                        NumberAnimation { from: 0.2; to: 1.0; duration: 250; easing.type: Easing.InOutQuad }
                                        NumberAnimation { from: 1.0; to: 0.2; duration: 250; easing.type: Easing.InOutQuad }
                                        NumberAnimation { to: 1.0; duration: 150 }
                                        onRunningChanged: if (!running) opacity = 1
                                    }
                                }
                            }

                            // Funciones de Resaltado y Desplazamiento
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
                                        var hlObj = searchHighlightComp.createObject(textEl);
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
                                    if (Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
                                        scrollAnimator.target = flickable;
                                        scrollAnimator.from = flickable.contentY;
                                        scrollAnimator.to = targetY;
                                        scrollAnimator.start();
                                    } else {
                                        scrollAnimator.stop();
                                        flickable.contentY = targetY;
                                    }
                                }
                            }

                            readonly property var _moduleSourceMap: ({
                                "WallpaperManager": "WallpaperManager.qml",
                                "ThemeManager": "ThemeManager.qml",
                                "AboutDistro": "AboutDistro.qml",
                                "AboutDotfiles": "AboutDotfiles.qml",
                                "AboutThisPC": "AboutThisPC.qml",
                                "AboutUpdates": "AboutUpdates.qml",
                                "BluetoothManager": "BluetoothManager.qml",
                                "WifiManager": "WifiManager.qml",
                                "AudioManager": "AudioManager.qml",
                                "DisplaysManager": "DisplaysManager.qml",
                                "IconThemeManager": "IconThemeManager.qml",
                                "FontManager": "FontManager.qml",
                                "EnergyManager": "EnergyManager.qml",
                                "DateTimeManager": "DateTimeManager.qml",
                                "LanguageManager": "LanguageManager.qml",
                                "UsersManager": "UsersManager.qml",
                                "RecordingManager": "RecordingManager.qml",
                                "ShortcutsManager": "ShortcutsManager.qml",
                                "StorageManager": "StorageManager.qml",
                                "AppLauncherManager": "AppLauncherManager.qml",
                                "SidePanelManager": "SidePanelManager.qml",
                                "WeatherManager": "WeatherManager.qml",
                                "LockscreenManager": "LockscreenManager.qml"
                            })

                            function getModuleSource(viewName) {
                                return (viewName && _moduleSourceMap[viewName]) ? _moduleSourceMap[viewName] : ""
                            }

                            // Inicialización en Carga
                            Component.onCompleted: {
                                contentPanel._syncFlatModulesModel()
                                win._rebuildFilterCache()
                            }

                            // Scroll animator mantenido para autoScrollTo
                            NumberAnimation {
                                id: scrollAnimator
                                property: "contentY"
                                duration: 350
                                easing.type: Easing.OutCubic
                            }

                            // Barra Superior en Modo Compacto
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
                                    color: menuBtnHover.hovered
                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                                        : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 0.35)
                                    border.color: menuBtnHover.hovered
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
                                            colorizationColor: menuBtnHover.hovered ? Theme.accent : Theme.text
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
                                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                        ColorAnimation { duration: 120 }
                                    }
                                    Behavior on border.color {
                                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                        ColorAnimation { duration: 120 }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    visible: win.currentModuleMeta !== null

                                    Image {
                                        width: 16
                                        height: 16
                                        sourceSize: Qt.size(16, 16)
                                        fillMode: Image.PreserveAspectFit
                                        source: {
                                            if (!win.currentModuleMeta)
                                                return ""
                                            if (win.currentModuleMeta.id === "distro" && DistroInfo.logoPath !== "")
                                                return DistroInfo.logoPath
                                            return Theme.iconsPath + win.currentModuleMeta.icon
                                        }
                                        layer.enabled: true
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: Theme.accent
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: win.currentModuleMeta ? win.currentModuleMeta.title : ""
                                        color: Theme.text
                                        font { pixelSize: Theme.fontSizeTitle; bold: true; family: Theme.fontFamily }
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            // Pool de módulos (preload progresivo)
                            Item {
                                id: wrapper
                                anchors.fill: parent
                                anchors.topMargin: rootItem.isCompactMode ? 48 : 14
                                anchors.leftMargin: 14
                                anchors.rightMargin: 14
                                anchors.bottomMargin: 14

                                Repeater {
                                    id: modRepeater
                                    model: flatModulesModel

                                    Loader {
                                        id: modLoader
                                        required property string modId
                                        required property string modView
                                        readonly property bool isActive: ConfigAppState.activeModuleId === modId

                                        anchors.fill: parent

                                        active: isActive
                                        visible: active
                                        opacity: isActive ? 1.0 : 0.0

                                        function _applySource() {
                                            if (!active) return
                                            var src = contentPanel.getModuleSource(modView)
                                            if (src !== "") {
                                                source = Qt.resolvedUrl(src)
                                            } else {
                                                sourceComponent = formComp
                                            }
                                        }

                                        Behavior on opacity {
                                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                            NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                                        }

                                        Component.onCompleted: _applySource()

                                        onActiveChanged: {
                                            if (active) {
                                                _applySource()
                                            } else if (contentPanel.getModuleSource(modView) !== "") {
                                                source = ""
                                            } else {
                                                sourceComponent = undefined
                                            }
                                        }

                                        onModViewChanged: {
                                            if (active) _applySource()
                                        }

                                        onIsActiveChanged: {
                                            if (isActive) {
                                                contentPanel.activeLoaderItem = item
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

                    // SIDEBAR BLUR (Backdrop blur en modo compacto)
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

                    // SIDEBAR CONTAINER (260px) - Drawer en compacto, fijado en escritorio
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
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            SpringAnimation {
                                spring: 12.0
                                damping: 0.65
                                mass: 1.0
                                epsilon: 1.5
                            }
                        }
                        Behavior on color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 180 } }                        Behavior on border.color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 180 } }
                        layer.enabled: rootItem.isCompactMode && rootItem.compactSidebarOpen && !GamemodeService.gamemodeActive
                        layer.effect: MultiEffect {
                            shadowEnabled: !GamemodeService.gamemodeActive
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

                            // Header usuario
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.topMargin: 2
                                Layout.bottomMargin: 4
                                spacing: 10

                                // Avatar (con fallback a inicial)
                                Rectangle {
                                    width: 36; height: 36; radius: 18
                                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                                    border.width: 1

                                    Text {
                                        anchors.centerIn: parent
                                        text: UserInfo.initial
                                        color: Theme.accent
                                        font { pixelSize: Theme.fontSizeTitleLarge; bold: true; family: Theme.fontFamilyDisplay }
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
                                            sourceSize: Qt.size(96, 96)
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

                            // 2. barra de búsqueda permanente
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

                                Behavior on border.color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 150 } }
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
                                        font { pixelSize: Theme.fontSizeBody; family: Theme.fontFamily }
                                        CustomTextCursor {}

                                        Timer {
                                            id: searchDebounceTimer
                                            interval: 120
                                            repeat: false
                                            onTriggered: {
                                                if (ConfigAppState.searchQuery !== searchInput.text)
                                                    ConfigAppState.searchQuery = searchInput.text
                                            }
                                        }

                                        Component.onDestruction: searchDebounceTimer.stop()

                                        onTextChanged: {
                                            if (text === "") {
                                                searchDebounceTimer.stop()
                                                if (ConfigAppState.searchQuery !== "")
                                                    ConfigAppState.searchQuery = ""
                                            } else {
                                                searchDebounceTimer.restart()
                                            }
                                        }

                                        Text {
                                            text: I18n.t("config.schema.search_placeholder")
                                            color: Theme.muted
                                            opacity: 1.0
                                            visible: searchInput.text === ""
                                            font { pixelSize: Theme.fontSizeBody; family: Theme.fontFamily }
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }

                                    // Botón borrar ()
                                    Rectangle {
                                        visible: searchInput.text !== ""
                                        width: 18; height: 18; radius: 9
                                        color: searchClearHover.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15) : "transparent"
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
                                        Behavior on color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 100 } }                                    }
                                }
                            }

                            // 3. separador visual
                            Rectangle {
                                Layout.fillWidth: true; height: 1
                                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                            }

                            // 4. lista de categorías y módulos
                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                Flickable {
                                    id: catFlickable
                                    anchors.fill: parent
                                    anchors.leftMargin: sidebarScrollBar.isShowing ? 12 : 6
                                    contentHeight: catColumn.implicitHeight
                                    flickableDirection: Flickable.VerticalFlick
                                    clip: true
                                    boundsBehavior: Flickable.StopAtBounds

                                    Rectangle {
                                        id: sidebarHighlight
                                        x: 0
                                        width: parent.width - (sidebarScrollBar.isShowing ? 6 : 0)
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
                                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && sidebarHighlight.animate
                                            SpringAnimation {
                                                spring: 12.0
                                                damping: 0.65
                                                mass: 1.0
                                                epsilon: 1.5
                                            }
                                        }
                                    }

                                        ColumnLayout {
                                            id: catColumn
                                            width: parent.width - (sidebarScrollBar.isShowing ? 6 : 0)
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
                                                        var cached = win._filterCache[catLayout.modelData.id]
                                                        return cached ? cached.length > 0 : win.countVisibleModules(modelData.modules) > 0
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
                                                            return win._filterCache[catLayout.modelData.id] || catLayout.modelData.modules
                                                        }

                                                        delegate: Rectangle {
                                                            id: modItem
                                                            required property var modelData
                                                            readonly property bool sel: ConfigAppState.activeModuleId === modelData.id

                                                            Layout.fillWidth: true
                                                            implicitHeight: 32
                                                            radius: 8
                                                            color: !modItem.sel && modHover.hovered
                                                                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07)
                                                                : "transparent"
                                                            Behavior on color {
                                                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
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
                                                                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                                                        ColorAnimation { duration: 120 }
                                                                    }
                                                                }

                                                                Image {
                                                                    width: 10; height: 10
                                                                    sourceSize: Qt.size(10,10)
                                                                    source: Theme.iconsPath + "chevron-right.svg"
                                                                    opacity: modItem.sel || modHover.hovered ? 0.55 : 0
                                                                    Behavior on opacity {
                                                                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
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
                                                                    if (rootItem.isCompactMode) {
                                                                        rootItem.compactSidebarOpen = false
                                                                    }
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    CustomScrollBar {
                                        id: sidebarScrollBar
                                        flickable: catFlickable
                                        anchors.left: parent.left
                                        anchors.top: parent.top
                                        anchors.bottom: parent.bottom
                                        z: 10
                                    }
                                }
                        }
                    }
                }

                Component {
                    id: formComp
                    SchemaForm {
                        moduleId: parent && parent.modId !== undefined ? parent.modId : ""
                    }
                }
            }

            ContextMenu {
                id: sharedContextMenu
            }
        }
    }
}
