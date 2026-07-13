// ConfigApp.qml — Ventana de configuración centralizada.
//
// Patrón:
//   • Scope con IpcHandler (target "configApp": toggle/open/close/select).
//   • LazyLoader: la FloatingWindow vive solo cuando ConfigAppState.visible.
//   • Layout: header de usuario arriba del sidebar (260px) + content panel.
//   • Estética: levantada de Designs/kitchen-sink.qml (Theme pywal, mismo
//     radius/padding/colores). Sin hardcoding visual nuevo.

import "."
import ".."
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
    // mismo ws + toggle → cierra. distinto ws → movetoworkspacesilent.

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
        var tls   = Hyprland.toplevels?.values ?? []
        for (var i = 0; i < tls.length; i++) {
            if (tls[i].title !== "qs-config") continue
            var tlWs = tls[i].workspace?.id ?? -1
            if (tlWs === curWs) { ConfigAppState.select("audio"); return }
            mixerIpcScope._pendingModule = "audio"
            ConfigAppState.close()
            mixerReopenTimer.restart()
            return
        }
        ConfigAppState.close()
        ConfigAppState.select("audio")
    }

    IpcHandler {
        target: "configApp"
        function toggle(): void {
            if (!ConfigAppState.visible) { ConfigAppState.open(); return }
            var curWs = Hyprland.focusedWorkspace?.id ?? -1
            var tls   = Hyprland.toplevels?.values ?? []
            for (var i = 0; i < tls.length; i++) {
                if (tls[i].title !== "qs-config") continue
                var tlWs = tls[i].workspace?.id ?? -1
                if (tlWs === curWs) { ConfigAppState.close(); return }
                // distinto workspace o cerrada externamente: recrear aquí
                ConfigAppState.close()
                reopenTimer.restart()
                return
            }
            // ventana cerrada externamente: recrear
            ConfigAppState.close()
            reopenTimer.restart()
        }
        function open(): void {
            if (!ConfigAppState.visible) { ConfigAppState.open(); return }
            var curWs = Hyprland.focusedWorkspace?.id ?? -1
            var tls   = Hyprland.toplevels?.values ?? []
            for (var i = 0; i < tls.length; i++) {
                if (tls[i].title !== "qs-config") continue
                var tlWs = tls[i].workspace?.id ?? -1
                if (tlWs === curWs) return  // ya visible aquí, nada que hacer
                // distinto workspace: recrear aquí
                ConfigAppState.close()
                reopenTimer.restart()
                return
            }
            // ventana cerrada externamente: recrear
            ConfigAppState.close()
            reopenTimer.restart()
        }
        function close(): void                   { ConfigAppState.close() }
        function select(moduleId: string): void {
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
            if (!ConfigAppState.visible) { ConfigAppState.select(moduleId); return }
            var curWs = Hyprland.focusedWorkspace?.id ?? -1
            var tls   = Hyprland.toplevels?.values ?? []
            for (var i = 0; i < tls.length; i++) {
                if (tls[i].title !== "qs-config") continue
                var tlWs = tls[i].workspace?.id ?? -1
                if (tlWs === curWs) { ConfigAppState.select(moduleId); return }
                root._pendingModuleId = moduleId
                ConfigAppState.close()
                reopenTimer.restart()
                return
            }
            ConfigAppState.close()
            ConfigAppState.select(moduleId)
        }
        function selectWifi(ssid: string, requiresPassword: bool): void {
            if (!ConfigAppState.visible) { ConfigAppState.selectWifi(ssid, requiresPassword); return }
            var curWs = Hyprland.focusedWorkspace?.id ?? -1
            var tls   = Hyprland.toplevels?.values ?? []
            for (var i = 0; i < tls.length; i++) {
                if (tls[i].title !== "qs-config") continue
                var tlWs = tls[i].workspace?.id ?? -1
                if (tlWs === curWs) { ConfigAppState.selectWifi(ssid, requiresPassword); return }
                root._pendingWifiSsid = ssid
                root._pendingWifiRequiresPassword = requiresPassword
                ConfigAppState.close()
                reopenTimer.restart()
                return
            }
            ConfigAppState.close()
            ConfigAppState.selectWifi(ssid, requiresPassword)
        }
    }

    // Linger 250ms para permitir animación de cierre (espejo OverviewApplet).
    property bool keepActive: false
    property string _pendingModuleId: ""
    property string _pendingWifiSsid: ""
    property bool   _pendingWifiRequiresPassword: false
    readonly property string searchQuery: ConfigAppState.searchQuery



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
    // Reapertura tras cierre externo o cambio de workspace.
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
                // Si ConfigApp se está abriendo en el módulo storage,
                // arrancar el polling (caso típico de abrir directamente
                // a Almacenamiento).
                if (ConfigAppState.activeModuleId === "storage") {
                    StorageInfo.startRemovablePolling();
                }
            } else {
                lingerTimer.restart()
                // Al cerrar ConfigApp, siempre detener el polling,
                // sin importar en qué módulo estemos.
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
            var tls = Hyprland.toplevels?.values ?? []
            for (var i = 0; i < tls.length; i++) {
                if (tls[i].title !== "qs-config") continue
                var tlWs = tls[i].workspace?.id ?? -1
                if (tlWs !== curWs && tlWs !== -1) {
                    Hyprland.dispatch("movetoworkspacesilent " + curWs + ",address:" + tls[i].address)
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
            implicitWidth:  920
            implicitHeight: 620
            minimumSize:    Qt.size(697, 294)
            color: "transparent"
            visible: ConfigAppState.visible

            onVisibleChanged: {
                if (visible) {
                    workspaceFixTimer._tries = 0
                    workspaceFixTimer.running = true
                }
            }

            // ── Contenedor raíz ──────────────────────────────────────────
            Item {
                id: rootItem
                anchors.fill: parent
                focus: true

                Keys.onEscapePressed: ConfigAppState.close()

                // ── Card background (kitchen-sink L209-222) ──────────────
                Rectangle {
                    anchors.fill: parent
                    radius: 0
                    color: Qt.hsva(Theme.surface.hsvHue,
                                   Math.min(1, Theme.surface.hsvSaturation),
                                   Math.min(1, Theme.surface.hsvValue + 0.06),
                                   GamemodeService.gamemodeActive ? 1.0 : 0.90)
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

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 14

                        // ════════════════════════════════════════════════
                        // SIDEBAR (260px)
                        // ════════════════════════════════════════════════
                        Rectangle {
                            Layout.preferredWidth: 260
                            Layout.fillHeight: true
                            radius: 12
                            color: Qt.hsva(Theme.surface.hsvHue,
                                           Math.min(1, Theme.surface.hsvSaturation),
                                           Math.min(1, Theme.surface.hsvValue + 0.04), 1)
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                            border.width: 1

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 8

                                // ── Header usuario ───────────────────────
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
                                            font { pixelSize: 16; bold: true; family: Theme.fontFamilyDisplay }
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
                                        font { pixelSize: 14; bold: true; family: Theme.fontFamily }
                                    }
                                }

                                // Barra de búsqueda
                                Rectangle {
                                    id: searchBarContainer
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 4
                                    Layout.rightMargin: 4
                                    Layout.topMargin: 2
                                    Layout.bottomMargin: 6
                                    implicitHeight: 36
                                    radius: 10
                                    color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 1)
                                    border.color: searchInput.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                                    border.width: 1

                                    Behavior on border.color {
                                        ColorAnimation { duration: 150 }
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 8
                                        spacing: 8

                                        Image {
                                            Layout.preferredWidth: 14
                                            Layout.preferredHeight: 14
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
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            verticalAlignment: TextInput.AlignVCenter
                                            color: Theme.text
                                            clip: true
                                            selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                                            selectedTextColor: Theme.text
                                            font { pixelSize: 12; family: Theme.fontFamily }

                                            onTextChanged: ConfigAppState.searchQuery = text

                                            cursorDelegate: Component {
                                                Rectangle {
                                                    width: 2.5
                                                    radius: 1.25
                                                    color: Theme.accent
                                                }
                                            }

                                            Text {
                                                text: I18n.t("config.schema.search_placeholder")
                                                color: Theme.muted
                                                opacity: 0.65
                                                visible: searchInput.text === ""
                                                font { pixelSize: 12; family: Theme.fontFamily }
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                        }

                                        // Botón borrar (✕)
                                        Rectangle {
                                            visible: searchInput.text !== ""
                                            width: 18
                                            height: 18
                                            radius: 9
                                            color: searchClearHover.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15) : "transparent"

                                            HoverHandler { id: searchClearHover }

                                            Text {
                                                font.family: Theme.fontFamily
                                                anchors.centerIn: parent
                                                text: "✕"
                                                color: Theme.muted
                                                font.pixelSize: 10
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    searchInput.text = "";
                                                    searchInput.forceActiveFocus();
                                                }
                                            }

                                            Behavior on color {
                                                ColorAnimation { duration: 100 }
                                            }
                                        }
                                    }
                                }

                                // Separador
                                Rectangle {
                                    Layout.fillWidth: true; height: 1
                                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                                }

                                // ── Lista de categorías ──────────────────
                                Flickable {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    contentHeight: catColumn.implicitHeight
                                    flickableDirection: Flickable.VerticalFlick
                                    clip: true
                                    boundsBehavior: Flickable.StopAtBounds

                                    ScrollBar.vertical: ScrollBar {
                                        policy: ScrollBar.AsNeeded
                                        visible: size < 1.0
                                        contentItem: Rectangle {
                                            implicitWidth: 4; radius: 2
                                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                                        }
                                    }

                                    // Highlight deslizante (un solo rect para toda la lista)
                                    Rectangle {
                                        id: sidebarHighlight
                                        x: 0
                                        width: parent.width - 12
                                        height: 32
                                        radius: 8
                                        z: 0
                                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                                        visible: ConfigAppState.activeModuleId !== "" && activeItem !== null && activeItem.visible
                                        property Item activeItem: null
                                        property bool animate: false
                                        y: {
                                            if (!activeItem || !activeItem.parent) return 0;
                                            var py = activeItem.parent ? activeItem.parent.y : 0;
                                            return activeItem.y + py;
                                        }
                                        onActiveItemChanged: {
                                            if (activeItem !== null) {
                                                Qt.callLater(function() {
                                                    sidebarHighlight.animate = true
                                                })
                                            }
                                        }
                                        Behavior on y {
                                            enabled: !GamemodeService.gamemodeActive && (sidebarHighlight.animate)
                                            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                                        }
                                    }

                                    ColumnLayout {
                                        id: catColumn
                                        width: parent.width - 10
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
                                                    var lang = I18n.currentLanguage; // Forzar reactividad
                                                    var strings = I18n.strings; // Forzar reactividad a las traducciones
                                                    return root.countVisibleModules(modelData.modules) > 0;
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
                                                            pixelSize: 10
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
                                                        var lang = I18n.currentLanguage; // Forzar reactividad
                                                        var strings = I18n.strings; // Forzar reactividad a las traducciones
                                                         var query = root.searchQuery; // Forzar reactividad a la búsqueda
                                                         return root.getFilteredModules(catLayout.modelData.modules);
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
                                                            enabled: !GamemodeService.gamemodeActive
                                                             ColorAnimation { duration: 80 } }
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
                                                                    pixelSize: 12
                                                                    bold: modItem.sel
                                                                    family: Theme.fontFamily
                                                                }
                                                                Behavior on color {
                                                                    enabled: !GamemodeService.gamemodeActive
                                                                     ColorAnimation { duration: 120 } }
                                                            }

                                                            Image {
                                                                width: 10; height: 10
                                                                sourceSize: Qt.size(10,10)
                                                                source: Theme.iconsPath + "chevron-right.svg"
                                                                opacity: modItem.sel || modHover.containsMouse ? 0.55 : 0
                                                                Behavior on opacity {
                                                                    enabled: !GamemodeService.gamemodeActive
                                                                     NumberAnimation { duration: 120 } }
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
                                                            onClicked: ConfigAppState.select(modItem.modelData.id)
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ════════════════════════════════════════════════
                        // CONTENT PANEL
                        // ════════════════════════════════════════════════
                        Rectangle {
                            id: contentPanel
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 12
                            color: Qt.hsva(Theme.surface.hsvHue,
                                           Math.min(1, Theme.surface.hsvSaturation),
                                           Math.min(1, Theme.surface.hsvValue + 0.04), 1)
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                            border.width: 1
                            clip: true

                            // ── Propiedades de Transición y Resaltado ──────
                            property string lastModuleId: ""
                            property int slideDirection: 1
                            property bool useLoaderB: false
                            property var activeHighlights: []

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

                            function adjustFlickables(item) {
                                if (GamemodeService.gamemodeActive) return;
                                if (!item) return;
                                if (item.contentY !== undefined && item.contentHeight !== undefined) {
                                    item.leftMargin = 8;
                                    item.rightMargin = 8;
                                    if (item.flickableDirection !== undefined) {
                                        item.flickableDirection = Flickable.VerticalFlick;
                                    }
                                }

                                if (item.item !== undefined && item.item !== null) {
                                    adjustFlickables(item.item);
                                }
                                if (item.contentItem !== undefined && item.contentItem !== null) {
                                    adjustFlickables(item.contentItem);
                                }
                                if (item.children) {
                                    for (var i = 0; i < item.children.length; i++) {
                                        adjustFlickables(item.children[i]);
                                    }
                                }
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

                            // ── Auxiliares de Navegación ──────────────────
                            function getModuleGlobalIndex(moduleId) {
                                var index = 0;
                                var cats = ConfigRegistry.categories;
                                for (var i = 0; i < cats.length; i++) {
                                    var mods = cats[i].modules;
                                    for (var j = 0; j < mods.length; j++) {
                                        if (mods[j].id === moduleId) {
                                            return index;
                                        }
                                        index++;
                                    }
                                }
                                return -1;
                            }

                            function updateTransitionDirection(newModuleId) {
                                if (lastModuleId !== "" && newModuleId !== lastModuleId) {
                                    var oldIdx = getModuleGlobalIndex(lastModuleId);
                                    var newIdx = getModuleGlobalIndex(newModuleId);
                                    if (oldIdx !== -1 && newIdx !== -1) {
                                        slideDirection = (newIdx > oldIdx) ? -1 : 1;
                                    }
                                }
                                lastModuleId = newModuleId;
                            }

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
                                return formComp;
                            }

                            // ── Inicialización en Carga ───────────────────
                            Component.onCompleted: {
                                var mid = ConfigAppState.activeModuleId;
                                var m = ConfigRegistry.findModule(mid);
                                if (m) {
                                    loaderA.activeModuleId = mid;
                                    loaderA.sourceComponent = getModuleComponent(m.view);
                                    loaderA.opacity = 1.0;
                                    loaderA.y = 0;
                                }
                            }

                            // ── Conexión de Estado del Módulo ─────────────
                            Connections {
                                target: ConfigAppState
                                function onSearchQueryChanged() {
                                    if (ConfigAppState.searchQuery === "") {
                                        contentPanel.clearHighlights();
                                    }
                                    var activeItem = contentPanel.useLoaderB ? loaderB.item : loaderA.item;
                                    if (activeItem) {
                                        Qt.callLater(function() {
                                            contentPanel.autoScrollAndHighlight(activeItem);
                                        });
                                    }
                                }
                                function onActiveModuleIdChanged() {
                                    var newModuleId = ConfigAppState.activeModuleId;
                                    if (!newModuleId) return;

                                    // Manejar el polling de discos extraíbles
                                    // según el módulo activo. La vista
                                    // StorageManager se mantiene viva dentro
                                    // del Loader aunque no esté visible, así
                                    // que no podemos depender de su
                                    // Component.onDestruction.
                                    if (newModuleId === "storage") {
                                        StorageInfo.startRemovablePolling();
                                    } else {
                                        StorageInfo.stopRemovablePolling();
                                    }

                                    contentPanel.updateTransitionDirection(newModuleId);
                                    contentPanel.useLoaderB = !contentPanel.useLoaderB;

                                    var newModule = ConfigRegistry.findModule(newModuleId);
                                    var comp = newModule ? contentPanel.getModuleComponent(newModule.view) : null;

                                    if (contentPanel.useLoaderB) {
                                        loaderB.opacity = 0.0;
                                        loaderB.y = -contentPanel.slideDirection * wrapper.height;
                                        loaderB.activeModuleId = newModuleId;
                                        loaderB.sourceComponent = comp;
                                    } else {
                                        loaderA.opacity = 0.0;
                                        loaderA.y = -contentPanel.slideDirection * wrapper.height;
                                        loaderA.activeModuleId = newModuleId;
                                        loaderA.sourceComponent = comp;
                                    }

                                    transitionAnimation.restart();
                                }
                            }

                            // ── Animadores ────────────────────────────────
                            NumberAnimation {
                                id: scrollAnimator
                                property: "contentY"
                                duration: 350
                                easing.type: Easing.OutCubic
                            }

                            ParallelAnimation {
                                id: transitionAnimation

                                NumberAnimation {
                                    target: loaderA
                                    property: "opacity"
                                    to: contentPanel.useLoaderB ? 0.0 : 1.0
                                    duration: GamemodeService.gamemodeActive ? 0 : 220
                                    easing.type: Easing.OutCubic
                                }
                                NumberAnimation {
                                    target: loaderA
                                    property: "y"
                                    to: contentPanel.useLoaderB ? (contentPanel.slideDirection * wrapper.height) : 0
                                    duration: GamemodeService.gamemodeActive ? 0 : 220
                                    easing.type: Easing.OutCubic
                                }

                                NumberAnimation {
                                    target: loaderB
                                    property: "opacity"
                                    to: contentPanel.useLoaderB ? 1.0 : 0.0
                                    duration: GamemodeService.gamemodeActive ? 0 : 220
                                    easing.type: Easing.OutCubic
                                }
                                NumberAnimation {
                                    target: loaderB
                                    property: "y"
                                    to: contentPanel.useLoaderB ? 0 : (-contentPanel.slideDirection * wrapper.height)
                                    duration: GamemodeService.gamemodeActive ? 0 : 220
                                    easing.type: Easing.OutCubic
                                }

                                onFinished: {
                                    if (contentPanel.useLoaderB) {
                                        loaderA.sourceComponent = null;
                                    } else {
                                        loaderB.sourceComponent = null;
                                    }
                                }
                            }

                            Item {
                                id: wrapper
                                anchors.fill: parent
                                anchors.margins: 14

                                Loader {
                                    id: loaderA
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    y: 0
                                    height: parent.height
                                    opacity: 1.0
                                    property string activeModuleId: ""
                                    sourceComponent: null

                                    onLoaded: {
                                        contentPanel.adjustFlickables(item);
                                        contentPanel.autoScrollAndHighlight(item);
                                    }
                                }

                                Loader {
                                    id: loaderB
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    y: 0
                                    height: parent.height
                                    opacity: 0.0
                                    property string activeModuleId: ""
                                    sourceComponent: null

                                    onLoaded: {
                                        contentPanel.adjustFlickables(item);
                                        contentPanel.autoScrollAndHighlight(item);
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
                        moduleId: parent && parent.activeModuleId !== undefined ? parent.activeModuleId : ""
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
                    id: emptyView
                    Item {
                        Text {
                            anchors.centerIn: parent
                            text: I18n.t("config.app.select_module")
                            color: Theme.muted
                            font { pixelSize: 13; family: Theme.fontFamily }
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
