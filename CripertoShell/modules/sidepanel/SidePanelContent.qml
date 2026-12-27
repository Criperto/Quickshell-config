// SidePanelContent.qml — Contenido principal del nuevo Side Panel

import "."
import "submenus"
import "components"

import CripertoShell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Bluetooth

ClippingRectangle {
    id: panelRoot
    readonly property Item hostPanel: panelRoot
    clip: true
    contentUnderBorder: true

    signal closeRequested()

    property int activePage: 0
    property bool useExternalDragGhost: false
    property var trayMenuHeightEstimator: null
    readonly property alias dragControllerRef: qsDragController
    readonly property alias catalogRef: panelCatalog
    readonly property bool wifiHardwareAvailable: WifiState.wifiAvailable
    readonly property bool btHardwareAvailable: BluetoothState.available || (Bluetooth.defaultAdapter !== null)

    onWifiHardwareAvailableChanged: {
        if (!wifiHardwareAvailable && wifiMenuOpen) closeWifiMenu();
    }
    onBtHardwareAvailableChanged: {
        if (!btHardwareAvailable && btMenuOpen) closeBtMenu();
    }
    onActivePageChanged: {
        if (activePage !== 0) {
            snapFinishAllCloseAnims()
        }
        mainContentLayer.opacity = Qt.binding(function() { return panelRoot.mainContentTargetOpacity })
    }

    Keys.onEscapePressed: (event) => {
        if (panelRoot.wallpaperMenuOpen) {
            panelRoot.closeWallpaperMenu();
            event.accepted = true;
        } else if (panelRoot.anySubmenuOpen) {
            panelRoot.closeAllMorphMenus();
            event.accepted = true;
        } else if (qs && qs.editMode) {
            if (qsDragController.active) qsDragController.cancelDrag();
            else qs.editMode = false;
            event.accepted = true;
        } else if (panelRoot.activePage !== 0) {
            panelRoot.activePage = 0;
            event.accepted = true;
        } else {
            panelRoot.closeRequested();
            event.accepted = true;
        }
    }

    Component.onCompleted: {
        NotificationStore.markAllRead()
        osdDismissCheckTimer.restart()
    }
    Component.onDestruction: {
        osdDismissCheckTimer.stop()
        pageSwitchSubmenuTimer.stop()
    }
    onVisibleChanged: {
        if (visible) {
            NotificationStore.markAllRead()
            osdDismissCheckTimer.restart()
        } else {
            osdDismissCheckTimer.stop()
        }
    }

    QuickSettingsCatalog {
        id: panelCatalog
        panelRoot: panelRoot
    }

    QuickSettingsDragController {
        id: qsDragController
        gridItem: qs
        poolItem: availPool
    }

    readonly property bool wifiMenuOpen: morphingWifiCard.menuOpen
    property var  wifiButtonGeom: ({ x: 16, y: 100, width: 184, height: 52 })
    property bool wifiFromGrid: true
    property bool wifiCompactMode: false
    readonly property bool btMenuOpen: morphingBtCard.menuOpen
    property var  btButtonGeom: ({ x: 200, y: 100, width: 184, height: 52 })
    property bool btFromGrid: true
    property bool btCompactMode: false
    readonly property bool morphingBtCardElevated: morphingBtCard.elevated
    readonly property color btOnColor: Theme.accent
    readonly property color activeBtColor: btEnabled ? btOnColor : wifiOffColor

    readonly property bool volMenuOpen: morphingVolCard.menuOpen
    property var  volButtonGeom: ({ x: 260, y: 160, width: 38, height: 38 })
    property bool volFromGrid: true
    readonly property bool morphingVolCardElevated: morphingVolCard.elevated
    readonly property color activeVolColor: wifiOffColor

    readonly property bool privacyMenuOpen: morphingPrivacyCard.menuOpen
    readonly property bool privacyExpandedToFull: privacyMenuOpen && privacyLoader.item && Boolean(privacyLoader.item.needsFullExpand)
    readonly property bool trayMenuOpen: morphingTrayCard.menuOpen
    readonly property bool trayExpandedToFull: trayMenuOpen && trayLoader.item && Boolean(trayLoader.item.needsFullExpand)
    onTrayExpandedToFullChanged: {
        if (trayMenuOpen && !morphingTrayCard.animating) {
            mainContentLayer.opacity = Qt.binding(function() { return panelRoot.mainContentTargetOpacity })
        }
    }
    readonly property bool hasActiveTrayApp: trayMenuOpen && trayLoader.item !== null && trayLoader.item.currentApp !== null
    property string requestedTrayApp: ""
    property var  trayButtonGeom: ({ x: topCenterOriginX, y: 16, width: 45, height: 4 })
    property bool trayFromGrid: false
    property bool trayCompactMode: false
    readonly property bool morphingTrayCardElevated: morphingTrayCard.elevated

    readonly property bool powerprofileMenuOpen: morphingPowerCard.menuOpen
    property var  powerprofileButtonGeom: ({ x: topCenterOriginX, y: 16, width: 45, height: 4 })
    property bool powerprofileFromGrid: false
    property bool powerprofileCompactMode: false
    readonly property bool morphingPowerCardElevated: morphingPowerCard.elevated

    readonly property bool wallpaperMenuOpen: morphingWallpaperCard.menuOpen
    property var  wallpaperButtonGeom: ({ x: topCenterOriginX, y: 16, width: 45, height: 4 })
    property bool wallpapersFromGrid: false
    property bool wallpapersCompactMode: false
    readonly property bool morphingWallpaperCardElevated: morphingWallpaperCard.elevated
    readonly property color wallpaperTopBgColor: Theme.elevatedSurface(
        Theme.surface, 0.05, -0.04,
        (GamemodeService.gamemodeActive || !HyprlandConfig.blurEnabled) ? 1.0 : 0.72)
    readonly property bool anySubmenuOpen: wifiMenuOpen || btMenuOpen || volMenuOpen || privacyMenuOpen || recordingMenuOpen || trayMenuOpen || powerprofileMenuOpen || wallpaperMenuOpen
    readonly property bool anySubmenuBlocking: morphingWifiCard.inputBlockingActive
        || morphingBtCard.inputBlockingActive
        || morphingVolCard.inputBlockingActive
        || morphingPrivacyCard.inputBlockingActive
        || morphingRecordCard.inputBlockingActive
        || morphingTrayCard.inputBlockingActive
        || morphingPowerCard.inputBlockingActive
        || morphingWallpaperCard.inputBlockingActive
    readonly property bool mainContentEnabled: panelRoot.activePage === 0
        && !wifiMenuOpen
        && !btMenuOpen
        && !volMenuOpen
        && !recordingMenuOpen
        && !powerprofileMenuOpen
        && !wallpaperMenuOpen
        && !panelRoot.trayExpandedToFull
        && !panelRoot.privacyExpandedToFull
    readonly property bool notifsObscuredByPanel: activePage !== 0 || wifiMenuOpen || btMenuOpen || volMenuOpen || wallpaperMenuOpen || trayExpandedToFull || privacyExpandedToFull
    readonly property bool isNormalMenuVisible: visible && !notifsObscuredByPanel && !recordingMenuOpen && !powerprofileMenuOpen
    onIsNormalMenuVisibleChanged: {
        if (isNormalMenuVisible) osdDismissCheckTimer.restart()
        else osdDismissCheckTimer.stop()
    }
    Timer {
        id: osdDismissCheckTimer
        interval: 32
        repeat: false
        onTriggered: {
            if (panelRoot.isNormalMenuVisible) {
                NotificationStore.clearOsd(true)
            }
        }
    }
    readonly property real mainContentTargetOpacity: (panelRoot.wallpaperMenuOpen || panelRoot.trayExpandedToFull || panelRoot.privacyExpandedToFull) ? 0 : (panelRoot.activePage === 0 ? 1 : 0)

    property real topSectionHeight: 220
    readonly property bool morphingPrivacyCardElevated: morphingPrivacyCard.elevated

    // Nightlight / Hyprsunset synchronization
    SystemClock {
        id: _nightlightClock
        precision: SystemClock.Minutes
    }
    readonly property var currentTime: _nightlightClock.date

    readonly property bool nightlightScheduledActive: {
        var startH = DisplaysState.sunsetStartHour
        var startM = DisplaysState.sunsetStartMin
        var endH   = DisplaysState.sunsetEndHour
        var endM   = DisplaysState.sunsetEndMin
        var now    = panelRoot.currentTime
        var curM   = now.getHours() * 60 + now.getMinutes()
        var startMins = startH * 60 + startM
        var endMins   = endH * 60 + endM

        if (startMins === endMins) return true
        if (startMins < endMins) {
            return curM >= startMins && curM < endMins
        } else {
            return curM >= startMins || curM < endMins
        }
    }

    readonly property bool nightlightActive: {
        if (!DisplaysState.sunsetEnabled) return false
        if (!DisplaysState.sunsetScheduled) return true
        return nightlightScheduledActive
    }

    readonly property string nightlightSubtitle: {
        if (!DisplaysState.sunsetEnabled || !DisplaysState.sunsetScheduled) return ""
        var pad = function(n) { return (n < 10 ? "0" : "") + n }
        if (nightlightActive) {
            var endTimeStr = pad(DisplaysState.sunsetEndHour) + ":" + pad(DisplaysState.sunsetEndMin)
            return I18n.t("applets.quicksettings.until_time", "Hasta las %1").replace("%1", endTimeStr)
        } else {
            var startTimeStr = pad(DisplaysState.sunsetStartHour) + ":" + pad(DisplaysState.sunsetStartMin)
            return I18n.t("applets.quicksettings.at_time", "A las %1").replace("%1", startTimeStr)
        }
    }

    readonly property bool recordingActive: RecordingState.recording
    readonly property bool recordingMenuOpen: morphingRecordCard.menuOpen
    property var  recordingButtonGeom: ({ x: 200, y: 160, width: 184, height: 52 })
    property bool recordingFromGrid: true
    property bool recordingCompactMode: false
    readonly property bool morphingRecordCardElevated: morphingRecordCard.elevated

    // Trackers Pipewire para slider de volumen
    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink]
    }

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property real volumeLevel: (sink && sink.audio) ? sink.audio.volume : 0.0
    readonly property bool volumeMuted: (sink && sink.audio) ? sink.audio.muted : false

    // Bluetooth
    readonly property BluetoothAdapter btAdapter: Bluetooth.defaultAdapter
    readonly property bool btEnabled: BluetoothState.enabled || (btAdapter ? btAdapter.enabled : false)

    // Fondo general del panel
    // Utiliza el color y opacidad de los applets definidos en BarStyleConfig
    readonly property bool isLeftPosition: SidePanelConfig.position === "izquierda"
    readonly property bool isFloatingMode: SidePanelConfig.effectiveStyleMode === "floating" && SidePanelConfig.effectiveMargin > 0
    readonly property real topCenterOriginX: Math.round((panelRoot.width - 45) / 2)

    topLeftRadius: (isLeftPosition && !isFloatingMode) ? 0 : SidePanelConfig.effectiveCornerRadius
    bottomLeftRadius: (isLeftPosition && !isFloatingMode) ? 0 : SidePanelConfig.effectiveCornerRadius
    topRightRadius: (!isLeftPosition && !isFloatingMode) ? 0 : SidePanelConfig.effectiveCornerRadius
    bottomRightRadius: (!isLeftPosition && !isFloatingMode) ? 0 : SidePanelConfig.effectiveCornerRadius

    color: Theme.elevatedSurface(Theme.surface, 0.10, -0.04, SidePanelConfig.effectiveBgOpacity)
    border.width: 1
    border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)

    // Colores dinámicos uniformes para Wi-Fi (solamente 2 estados ON / OFF con 100% opacidad)
    readonly property color wifiOnColor: Theme.accent
    readonly property color wifiOffColor: Theme.elevatedSurface(Theme.surface, 0.14, -0.10, 1.0)
    readonly property color wifiOffTextColor: Theme.textOn(wifiOffColor)
    readonly property color activeWifiColor: WifiState.wifiEnabled ? wifiOnColor : wifiOffColor
    readonly property bool morphingCardElevated: morphingWifiCard.elevated

    function toggleWifiRadio() {
        var newState = !WifiState.wifiEnabled
        WifiState.wifiEnabled = newState
        Quickshell.execDetached(["nmcli", "radio", "wifi", newState ? "on" : "off"])
    }

    // Deduplicated menu functions
    
    function _getTileOriginSpec(tileId) {
        switch (tileId) {
        case "wifi":         return { geomProp: "wifiButtonGeom",         compactProp: "wifiCompactMode",         fromProp: "wifiFromGrid",         card: morphingWifiCard };
        case "bluetooth":    return { geomProp: "btButtonGeom",           compactProp: "btCompactMode",           fromProp: "btFromGrid",           card: morphingBtCard };
        case "recording":    return { geomProp: "recordingButtonGeom",    compactProp: "recordingCompactMode",    fromProp: "recordingFromGrid",    card: morphingRecordCard };
        case "tray":         return { geomProp: "trayButtonGeom",         compactProp: "trayCompactMode",         fromProp: "trayFromGrid",         card: morphingTrayCard };
        case "powerprofile": return { geomProp: "powerprofileButtonGeom", compactProp: "powerprofileCompactMode", fromProp: "powerprofileFromGrid", card: morphingPowerCard };
        case "wallpapers":   return { geomProp: "wallpaperButtonGeom",    compactProp: "wallpapersCompactMode",   fromProp: "wallpapersFromGrid",   card: morphingWallpaperCard };
        default:             return null;
        }
    }

    function _applyTileOrigin(tileId, resetMissingToTopCenter) {
        var spec = _getTileOriginSpec(tileId);
        if (!spec) return;
        var info = qs ? qs.getTileMountInfo(tileId) : null;
        if (info) {
            panelRoot[spec.geomProp] = { x: info.x, y: info.y, width: info.width, height: info.height };
            panelRoot[spec.compactProp] = info.compact;
            panelRoot[spec.fromProp] = true;
        } else {
            if (resetMissingToTopCenter) {
                panelRoot[spec.geomProp] = { x: panelRoot.topCenterOriginX, y: 16, width: 45, height: 4 };
                panelRoot[spec.compactProp] = false;
            }
            panelRoot[spec.fromProp] = false;
        }
    }

    function refreshTileGeom(tileId) {
        if (panelRoot.activePage !== 0 || !qs) return;
        var spec = _getTileOriginSpec(tileId);
        if (!spec || spec.card.menuOpen || spec.card.animating) return;
        _applyTileOrigin(tileId, false);
    }

    function refreshVolumeChevronGeom() {
        if (panelRoot.activePage !== 0 || !qs) return;
        if (morphingVolCard.menuOpen || morphingVolCard.animating) return;
        var vInfo = qs.getVolumeChevronMountInfo();
        if (vInfo) {
            panelRoot.volButtonGeom = vInfo;
            panelRoot.volFromGrid = true;
        } else {
            panelRoot.volFromGrid = false;
        }
    }

    function _syncMenuOrigin(cleanName) {
        if (cleanName === "privacy") {
            return;
        }
        if (cleanName === "vol") {
            var v = qs ? qs.getVolumeChevronMountInfo() : null;
            if (v) {
                panelRoot.volButtonGeom = v;
                panelRoot.volFromGrid = true;
            } else {
                panelRoot.volButtonGeom = { x: panelRoot.topCenterOriginX, y: 16, width: 45, height: 4 };
                panelRoot.volFromGrid = false;
            }
            return;
        }
        var mappedId = (cleanName === "bt") ? "bluetooth" : cleanName;
        _applyTileOrigin(mappedId, true);
    }

    function _normalizeMenuName(name) {
        var clean = (name || "").toString().toLowerCase().trim()
        if (clean === "systemtray" || clean === "bandeja") return "tray"
        if (clean === "bluetooth") return "bt"
        if (clean === "volume" || clean === "audio" || clean === "sound" || clean === "mixer") return "vol"
        if (clean === "grabacion" || clean === "rec") return "recording"
        if (clean === "privacidad") return "privacy"
        if (clean === "network" || clean === "red") return "wifi"
        if (clean === "energia" || clean === "power" || clean === "powerprofile") return "powerprofile"
        return clean
    }

    function _morphCardsMap() {
        return {
            wifi: morphingWifiCard,
            bt: morphingBtCard,
            vol: morphingVolCard,
            recording: morphingRecordCard,
            privacy: morphingPrivacyCard,
            tray: morphingTrayCard,
            powerprofile: morphingPowerCard,
            wallpapers: morphingWallpaperCard
        }
    }

    function closeAllMorphMenus(exceptName) {
        var clean = _normalizeMenuName(exceptName)
        var cards = _morphCardsMap()
        for (var key in cards) {
            if (clean !== key && cards[key].menuOpen)
                cards[key].close()
        }
    }

    function openMorphMenu(name, param) {
        var clean = _normalizeMenuName(name)
        if (clean === "wifi" && !panelRoot.wifiHardwareAvailable) return;
        if (clean === "bt" && !panelRoot.btHardwareAvailable) return;
        if (clean === "wallpapers") {
            openWallpaperMenu(param || "");
            return;
        }
        if (clean === "tray") {
            openTrayMenu(param || "");
            return;
        }
        var cards = _morphCardsMap()
        var card = cards[clean]
        if (!card || card.menuOpen) return

        resetSubmenus()
        _syncMenuOrigin(clean)
        card.open()
    }

    function isTrayAppActive(appKey) {
        if (!trayMenuOpen || !trayLoader.item || !trayLoader.item.currentApp) return false;
        if (!appKey || appKey === "") return false;
        if (typeof trayLoader.item.isAppMatchKey === "function")
            return trayLoader.item.isAppMatchKey(trayLoader.item.currentApp, appKey);
        return false;
    }

    function openTrayMenu(appKey) {
        var key = (appKey !== undefined && appKey !== null) ? appKey.toString().trim() : "";
        if (key === "__grid__") key = "";
        if (morphingTrayCard.menuOpen) {
            panelRoot.requestedTrayApp = key;
            if (trayLoader.item) {
                if (key !== "" && typeof trayLoader.item.openAppByKey === "function") {
                    trayLoader.item.openAppByKey(key, false);
                } else if (key === "" && typeof trayLoader.item.resetView === "function") {
                    trayLoader.item.resetView(true);
                }
            }
            return;
        }
        resetSubmenus();
        panelRoot.requestedTrayApp = key;
        _syncMenuOrigin("tray");
        morphingTrayCard.open();
    }

    function closeWifiMenu() { morphingWifiCard.close() }
    function closeBtMenu() { morphingBtCard.close() }
    function closeVolMenu() { morphingVolCard.close() }
    function closeRecordingMenu() { morphingRecordCard.close() }
    function closePrivacyMenu() { morphingPrivacyCard.close() }
    function closeTrayMenu() { morphingTrayCard.close() }
    function closePowerMenu() { morphingPowerCard.close() }

    function openWallpaperMenu(provider) {
        var prov = (provider !== undefined && provider !== null) ? provider.toString().trim() : "";
        if (morphingWallpaperCard.menuOpen) {
            if (prov !== "") BooruService.openWithProvider(prov);
            if (wallpaperSubmenuLoader.item && typeof wallpaperSubmenuLoader.item.focusInput === "function") {
                wallpaperSubmenuLoader.item.focusInput();
            }
            return;
        }
        closeAllMorphMenus("wallpapers");
        snapFinishAllCloseAnims();
        _syncMenuOrigin("wallpapers");
        BooruService.openWithProvider(prov);
        morphingWallpaperCard.open();
        if (wallpaperSubmenuLoader.item && typeof wallpaperSubmenuLoader.item.focusInput === "function") {
            Qt.callLater(function() {
                if (wallpaperSubmenuLoader.item && panelRoot.wallpaperMenuOpen) {
                    wallpaperSubmenuLoader.item.focusInput();
                }
            });
        }
    }

    function closeWallpaperMenu() {
        if (!morphingWallpaperCard.menuOpen) return;
        morphingWallpaperCard.close();
    }

    function snapFinishAllCloseAnims() {
        var cards = [morphingWifiCard, morphingBtCard, morphingVolCard, morphingPrivacyCard, morphingRecordCard, morphingTrayCard, morphingPowerCard, morphingWallpaperCard]
        for (var i = 0; i < cards.length; i++)
            cards[i].snapFinishClose()
    }

    function resetSubmenus() {
        var cards = [morphingWifiCard, morphingBtCard, morphingVolCard, morphingPrivacyCard, morphingRecordCard, morphingTrayCard, morphingPowerCard, morphingWallpaperCard]
        for (var i = 0; i < cards.length; i++)
            cards[i].resetState()

        panelRoot.requestedTrayApp = ""
        if (qs) qs.editMode = false;
        mainContentLayer.opacity = Qt.binding(function() { return panelRoot.mainContentTargetOpacity; });
        topSectionGroup.opacity = 1;
        activePage = 0;
    }

    Timer {
        id: pageSwitchSubmenuTimer
        interval: 280
        repeat: false
        property string pendingSubmenu: ""
        property string pendingSubmenuParam: ""
        onTriggered: {
            var sub = pendingSubmenu
            var arg = pendingSubmenuParam
            pendingSubmenu = ""
            pendingSubmenuParam = ""
            openMorphMenu(_normalizeMenuName(sub), arg)
        }
    }

    function openSubmenuByName(name, param) {
        if (!name) return
        var clean = name.toString().toLowerCase().trim()
        var arg = (param !== undefined && param !== null) ? param.toString().trim() : ""
        if (clean === "wallpapers" || clean === "wallpaper" || clean === "fondos" || clean === "wallpaper_searcher" || clean === "wallhaven" || clean === "booru") {
            openWallpaperMenu(arg)
            return
        }
        if (clean === "calendar" || clean === "calendario" || clean === "clock" || clean === "reloj") {
            resetSubmenus()
            activePage = 1
            return
        }
        if (panelRoot.activePage !== 0) {
            resetSubmenus()
            panelRoot.activePage = 0
            pageSwitchSubmenuTimer.pendingSubmenu = clean
            pageSwitchSubmenuTimer.pendingSubmenuParam = arg
            pageSwitchSubmenuTimer.restart()
            return
        }
        openMorphMenu(_normalizeMenuName(clean), arg)
    }

    // Capa principal de elementos
    Item {
        id: mainContentLayer
        z: 10
        x: panelRoot.activePage === 0 ? 0 : -60
        y: 16
        width: parent.width
        height: parent.height - 44
        opacity: panelRoot.mainContentTargetOpacity
        visible: opacity > 0
        enabled: panelRoot.mainContentEnabled

        Behavior on x {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
        }
        Behavior on opacity {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 16

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                ColumnLayout {
                    id: topSectionGroup
                    Layout.fillWidth: true
                    Layout.leftMargin: 16
                    Layout.rightMargin: 16
                    spacing: 16
                    enabled: !panelRoot.anySubmenuBlocking

                    onImplicitHeightChanged: {
                        if (implicitHeight > 0) {
                            panelRoot.topSectionHeight = implicitHeight
                        }
                    }

                    // 1. SECCIÓN DE BATERÍA (Condicional y Suelta)
                    BatterySection {}

                    // 2. sección ajustes rápidos
                    QuickSettingsGrid {
                        id: qs
                        panelRoot: hostPanel
                        dragController: qsDragController
                        onEditModeChanged: {
                            if (!editMode) qsDragController.cancelDrag();
                        }
                    }
                }

                // Espaciador dinámico animado cuando un submenú (Privacidad / Grabación / Bandeja / Energía) supera topSectionHeight
                Item {
                    id: submenuOverflowSpacer
                    Layout.fillWidth: true
                    readonly property real _cardH: {
                        if (panelRoot.privacyMenuOpen && !panelRoot.privacyExpandedToFull) return morphingPrivacyCard.expandedHeight;
                        if (panelRoot.recordingMenuOpen) return morphingRecordCard.expandedHeight;
                        if (panelRoot.powerprofileMenuOpen) return morphingPowerCard.expandedHeight;
                        if (panelRoot.trayMenuOpen && !panelRoot.trayExpandedToFull) return morphingTrayCard.expandedHeight;
                        return 0;
                    }
                    implicitHeight: Math.max(0, _cardH - panelRoot.topSectionHeight)
                    visible: implicitHeight > 0.5
                    Behavior on implicitHeight {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        SpringAnimation { spring: 5.5; damping: 0.42; epsilon: 0.25 }
                    }
                }
            }

            // 3. sección notificaciones (oculta en editMode estilo Android)
            NotificationSection {
                id: notifSection
                panelRoot: hostPanel
                visible: !qs.editMode
                opacity: qs.editMode ? 0 : 1
                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }
            }

            // 4. cajón inferior de botones disponibles (solo en editMode)
            QuickSettingsAvailablePool {
                id: availPool
                panelRoot: hostPanel
                dragController: qsDragController
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                visible: qs.editMode
                opacity: qs.editMode ? 1 : 0
                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }
            }
        }
    }

    // Fallback local cuando SidePanelContent corre embebido sin ventana Wayland padre
    QuickSettingDragGhost {
        id: dragGhostOverlay
        anchors.fill: parent
        z: 60
        dragController: panelRoot.useExternalDragGhost ? null : qsDragController
        catalog: panelCatalog
        panelRoot: panelRoot
        hostBoundsWidth: panelRoot.width
        hostBoundsHeight: panelRoot.height
    }

    MorphingMenuCard {
        id: morphingWifiCard
        panelRoot: panelRoot
        mainContentLayer: mainContentLayer
        collapsedX: (panelRoot.wifiFromGrid ? panelRoot.wifiButtonGeom.x : panelRoot.topCenterOriginX) + mainContentLayer.x
        collapsedY: panelRoot.wifiFromGrid ? panelRoot.wifiButtonGeom.y : 16
        collapsedWidth: panelRoot.wifiFromGrid ? panelRoot.wifiButtonGeom.width : 45
        collapsedHeight: panelRoot.wifiFromGrid ? panelRoot.wifiButtonGeom.height : 4
        collapsedRadius: panelRoot.wifiFromGrid ? 16 : SidePanelConfig.effectiveCornerRadius
        expandedWidth: Math.max(300, panelRoot.width - 32)
        expandedHeight: Math.max(400, panelRoot.height - 32)
        color: panelRoot.activeWifiColor
        contentTextColor: WifiState.wifiEnabled ? Theme.textOn(panelRoot.activeWifiColor) : panelRoot.wifiOffTextColor
        fadeFromZero: !(panelRoot.wifiFromGrid && panelRoot.wifiHardwareAvailable)
        fadeOutToZeroOnClose: !(panelRoot.wifiFromGrid && panelRoot.wifiHardwareAvailable)
        keepVisibleWhenClosed: panelRoot.wifiFromGrid && panelRoot.wifiHardwareAvailable
        hasButtonContent: panelRoot.wifiFromGrid && panelRoot.wifiHardwareAvailable
        absorbClicks: true

        buttonChildren: QuickSettingTile {
            anchors.fill: parent
            interactive: false
            hideWhenElevated: false
            animateColor: false
            compactMode: panelRoot.wifiCompactMode
            tileSpec: panelCatalog.getTileSpec("wifi")
        }

        detailChildren: Loader {
            anchors.fill: parent
            active: morphingWifiCard.menuOpen || morphingWifiCard.animating
            sourceComponent: Component {
                WifiSubmenu {
                    panelRoot: hostPanel
                    morphingCard: morphingWifiCard
                }
            }
        }
    }

    MorphingMenuCard {
        id: morphingBtCard
        panelRoot: panelRoot
        mainContentLayer: mainContentLayer
        collapsedX: (panelRoot.btFromGrid ? panelRoot.btButtonGeom.x : panelRoot.topCenterOriginX) + mainContentLayer.x
        collapsedY: panelRoot.btFromGrid ? panelRoot.btButtonGeom.y : 16
        collapsedWidth: panelRoot.btFromGrid ? panelRoot.btButtonGeom.width : 45
        collapsedHeight: panelRoot.btFromGrid ? panelRoot.btButtonGeom.height : 4
        collapsedRadius: panelRoot.btFromGrid ? 16 : SidePanelConfig.effectiveCornerRadius
        expandedWidth: Math.max(300, panelRoot.width - 32)
        expandedHeight: Math.max(400, panelRoot.height - 32)
        color: panelRoot.activeBtColor
        contentTextColor: panelRoot.btEnabled ? Theme.textOn(panelRoot.activeBtColor) : panelRoot.wifiOffTextColor
        fadeFromZero: !(panelRoot.btFromGrid && panelRoot.btHardwareAvailable)
        fadeOutToZeroOnClose: !(panelRoot.btFromGrid && panelRoot.btHardwareAvailable)
        keepVisibleWhenClosed: panelRoot.btFromGrid && panelRoot.btHardwareAvailable
        hasButtonContent: panelRoot.btFromGrid && panelRoot.btHardwareAvailable
        absorbClicks: true

        buttonChildren: QuickSettingTile {
            anchors.fill: parent
            interactive: false
            hideWhenElevated: false
            animateColor: false
            compactMode: panelRoot.btCompactMode
            tileSpec: panelCatalog.getTileSpec("bluetooth")
        }

        detailChildren: Loader {
            anchors.fill: parent
            active: morphingBtCard.menuOpen || morphingBtCard.animating
            sourceComponent: Component {
                BluetoothSubmenu {
                    panelRoot: hostPanel
                    morphingCard: morphingBtCard
                }
            }
        }
    }

    MorphingMenuCard {
        id: morphingVolCard
        panelRoot: panelRoot
        mainContentLayer: mainContentLayer
        collapsedX: (panelRoot.volFromGrid ? panelRoot.volButtonGeom.x : panelRoot.topCenterOriginX) + mainContentLayer.x
        collapsedY: panelRoot.volFromGrid ? panelRoot.volButtonGeom.y : 16
        collapsedWidth: panelRoot.volFromGrid ? panelRoot.volButtonGeom.width : 45
        collapsedHeight: panelRoot.volFromGrid ? panelRoot.volButtonGeom.height : 4
        collapsedRadius: panelRoot.volFromGrid ? 14 : SidePanelConfig.effectiveCornerRadius
        expandedWidth: Math.max(300, panelRoot.width - 32)
        expandedHeight: Math.max(400, panelRoot.height - 32)
        color: panelRoot.volMenuOpen ? panelRoot.activeVolColor : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
        contentTextColor: panelRoot.wifiOffTextColor
        fadeFromZero: !panelRoot.volFromGrid
        fadeOutToZeroOnClose: !panelRoot.volFromGrid
        keepVisibleWhenClosed: panelRoot.volFromGrid
        useOpacityForVisible: panelRoot.volFromGrid
        hasButtonContent: panelRoot.volFromGrid
        absorbClicks: true

        buttonChildren: Item {
            anchors.fill: parent
            Image {
                anchors.centerIn: parent
                width: 16; height: 16
                source: Theme.iconsPath + "chevron-right.svg"
                sourceSize: Qt.size(16, 16)
                layer.enabled: true
                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.readableOn(Theme.accent, panelRoot.wifiOffColor, 4.0) }
            }
        }

        detailChildren: Loader {
            anchors.fill: parent
            active: morphingVolCard.menuOpen || morphingVolCard.animating
            sourceComponent: Component {
                AudioSubmenu {
                    panelRoot: hostPanel
                    morphingCard: morphingVolCard
                }
            }
        }
    }

    MorphingMenuCard {
        id: morphingPrivacyCard
        panelRoot: panelRoot
        mainContentLayer: mainContentLayer
        topSectionGroup: topSectionGroup
        collapsedX: panelRoot.topCenterOriginX + mainContentLayer.x
        collapsedY: 16
        collapsedWidth: 45
        collapsedHeight: 4
        collapsedRadius: SidePanelConfig.effectiveCornerRadius
        expandedWidth: panelRoot.width - 32
        expandedHeight: panelRoot.privacyExpandedToFull
            ? Math.max(400, panelRoot.height - 32)
            : Math.max(panelRoot.topSectionHeight,
                (privacyLoader.item && privacyLoader.item.implicitHeight > 0)
                    ? privacyLoader.item.implicitHeight
                    : panelRoot.topSectionHeight)
        fadeFromZero: true
        fadeOutToZeroOnClose: true
        fadeMainLayer: panelRoot.privacyExpandedToFull
        fadeTopSection: true
        mainLayerOpacityOnOpen: panelRoot.privacyExpandedToFull ? 0 : 1
        restoreMainLayerOnClose: true
        dynamicHeightSpring: true
        absorbClicks: true
        requirePageZeroForVisible: true
        activePage: panelRoot.activePage
        detailMargins: 0
        color: PrivacyState.sshActive ? Theme.privacySsh : Theme.privacyCamMic

        detailChildren: Loader {
            id: privacyLoader
            anchors.fill: parent
            active: morphingPrivacyCard.menuOpen || morphingPrivacyCard.animating
            sourceComponent: Component {
                PrivacySubmenu {
                    panelRoot: hostPanel
                    morphingCard: morphingPrivacyCard
                }
            }
        }
    }

    MorphingMenuCard {
        id: morphingTrayCard
        panelRoot: panelRoot
        mainContentLayer: mainContentLayer
        topSectionGroup: topSectionGroup
        collapsedX: (panelRoot.trayFromGrid ? panelRoot.trayButtonGeom.x : panelRoot.topCenterOriginX) + mainContentLayer.x
        collapsedY: panelRoot.trayFromGrid ? panelRoot.trayButtonGeom.y : 16
        collapsedWidth: panelRoot.trayFromGrid ? panelRoot.trayButtonGeom.width : 45
        collapsedHeight: panelRoot.trayFromGrid ? panelRoot.trayButtonGeom.height : 4
        collapsedRadius: panelRoot.trayFromGrid ? 16 : SidePanelConfig.effectiveCornerRadius
        expandedWidth: panelRoot.width - 32
        expandedHeight: panelRoot.trayExpandedToFull
            ? Math.max(400, panelRoot.height - 32)
            : Math.max(panelRoot.topSectionHeight, (trayLoader.item && trayLoader.item.implicitHeight > 0) ? trayLoader.item.implicitHeight : panelRoot.topSectionHeight)
        fadeFromZero: !panelRoot.trayFromGrid
        fadeOutToZeroOnClose: !panelRoot.trayFromGrid
        fadeMainLayer: panelRoot.trayExpandedToFull
        fadeTopSection: true
        restoreMainLayerOnClose: true
        mainLayerOpacityOnOpen: panelRoot.trayExpandedToFull ? 0 : 1
        dynamicHeightSpring: true
        absorbClicks: true
        requirePageZeroForVisible: true
        activePage: panelRoot.activePage
        detailMargins: 0
        hasButtonContent: panelRoot.trayFromGrid
        keepVisibleWhenClosed: panelRoot.trayFromGrid
        color: panelRoot.wifiOffColor

        buttonChildren: QuickSettingTile {
            anchors.fill: parent
            interactive: false
            hideWhenElevated: false
            animateColor: false
            compactMode: panelRoot.trayCompactMode
            tileSpec: panelCatalog.getTileSpec("tray")
        }

        onBeforeOpen: function() {
            if (!trayLoader.item) return
            if (panelRoot.requestedTrayApp !== "" && typeof trayLoader.item.openAppByKey === "function") {
                trayLoader.item.openAppByKey(panelRoot.requestedTrayApp, true)
            } else if (typeof trayLoader.item.resetView === "function") {
                trayLoader.item.resetView(false)
            }
        }

        onAfterClose: function() {
            panelRoot.requestedTrayApp = ""
            if (trayLoader.item && typeof trayLoader.item.resetView === "function")
                trayLoader.item.resetView(false)
        }

        detailChildren: Loader {
            id: trayLoader
            anchors.fill: parent
            active: morphingTrayCard.menuOpen || morphingTrayCard.animating
            sourceComponent: Component {
                SystemTraySubmenu {
                    panelRoot: hostPanel
                    morphingCard: morphingTrayCard
                    initialAppKey: hostPanel ? hostPanel.requestedTrayApp : ""
                    externalMenuHeightEstimator: hostPanel ? hostPanel.trayMenuHeightEstimator : null
                }
            }
        }
    }

    MorphingMenuCard {
        id: morphingRecordCard
        panelRoot: panelRoot
        mainContentLayer: mainContentLayer
        topSectionGroup: topSectionGroup
        collapsedX: (panelRoot.recordingFromGrid ? panelRoot.recordingButtonGeom.x : panelRoot.topCenterOriginX) + mainContentLayer.x
        collapsedY: panelRoot.recordingFromGrid ? panelRoot.recordingButtonGeom.y : 16
        collapsedWidth: panelRoot.recordingFromGrid ? panelRoot.recordingButtonGeom.width : 45
        collapsedHeight: panelRoot.recordingFromGrid ? panelRoot.recordingButtonGeom.height : 4
        collapsedRadius: panelRoot.recordingFromGrid ? 16 : SidePanelConfig.effectiveCornerRadius
        expandedWidth: panelRoot.width - 32
        expandedHeight: Math.max(panelRoot.topSectionHeight,
            (recordLoader.item && recordLoader.item.implicitHeight > 0) ? recordLoader.item.implicitHeight : 184)
        fadeFromZero: !panelRoot.recordingFromGrid
        fadeOutToZeroOnClose: !panelRoot.recordingFromGrid
        fadeMainLayer: false
        fadeTopSection: true
        restoreMainLayerOnClose: false
        dynamicHeightSpring: true
        absorbClicks: true
        requirePageZeroForVisible: true
        activePage: panelRoot.activePage
        detailMargins: 0
        hasButtonContent: panelRoot.recordingFromGrid
        keepVisibleWhenClosed: panelRoot.recordingFromGrid
        color: RecordingState.recording ? Qt.rgba(0.92, 0.15, 0.15, 1.0) : panelRoot.wifiOffColor

        buttonChildren: QuickSettingTile {
            anchors.fill: parent
            interactive: false
            hideWhenElevated: false
            animateColor: false
            compactMode: panelRoot.recordingCompactMode
            tileSpec: panelCatalog.getTileSpec("recording")
        }

        detailChildren: Loader {
            id: recordLoader
            anchors.fill: parent
            active: morphingRecordCard.menuOpen || morphingRecordCard.animating
            sourceComponent: Component {
                RecordingSubmenu {
                    panelRoot: hostPanel
                    morphingCard: morphingRecordCard
                }
            }
        }
    }

    MorphingMenuCard {
        id: morphingPowerCard
        panelRoot: panelRoot
        mainContentLayer: mainContentLayer
        topSectionGroup: topSectionGroup
        collapsedX: (panelRoot.powerprofileFromGrid ? panelRoot.powerprofileButtonGeom.x : panelRoot.topCenterOriginX) + mainContentLayer.x
        collapsedY: panelRoot.powerprofileFromGrid ? panelRoot.powerprofileButtonGeom.y : 16
        collapsedWidth: panelRoot.powerprofileFromGrid ? panelRoot.powerprofileButtonGeom.width : 45
        collapsedHeight: panelRoot.powerprofileFromGrid ? panelRoot.powerprofileButtonGeom.height : 4
        collapsedRadius: panelRoot.powerprofileFromGrid ? 16 : SidePanelConfig.effectiveCornerRadius
        expandedWidth: panelRoot.width - 32
        expandedHeight: Math.max(panelRoot.topSectionHeight,
            (powerLoader.item && powerLoader.item.implicitHeight > 0)
                ? powerLoader.item.implicitHeight
                : Math.max(140, 88 + (CpuPowerService.modes ? CpuPowerService.modes.length : 2) * 54))
        fadeFromZero: !panelRoot.powerprofileFromGrid
        fadeOutToZeroOnClose: !panelRoot.powerprofileFromGrid
        fadeMainLayer: false
        fadeTopSection: true
        restoreMainLayerOnClose: false
        dynamicHeightSpring: true
        absorbClicks: true
        requirePageZeroForVisible: true
        activePage: panelRoot.activePage
        detailMargins: 0
        hasButtonContent: panelRoot.powerprofileFromGrid
        keepVisibleWhenClosed: panelRoot.powerprofileFromGrid
        color: panelRoot.wifiOffColor

        buttonChildren: QuickSettingTile {
            anchors.fill: parent
            interactive: false
            hideWhenElevated: false
            animateColor: false
            compactMode: panelRoot.powerprofileCompactMode
            tileSpec: panelCatalog.getTileSpec("powerprofile")
        }

        detailChildren: Loader {
            id: powerLoader
            anchors.fill: parent
            active: morphingPowerCard.menuOpen || morphingPowerCard.animating
            sourceComponent: Component {
                PowerProfileSubmenu {
                    panelRoot: hostPanel
                    morphingCard: morphingPowerCard
                }
            }
        }
    }

    // Capa página 2: reloj y calendario
    Loader {
        id: calendarPageLoader
        z: 10
        x: panelRoot.activePage === 1 ? 16 : 16 + 60
        y: 16
        width: parent.width - 32
        height: parent.height - 44
        opacity: (panelRoot.activePage === 1 && !panelRoot.wallpaperMenuOpen) ? 1 : 0
        visible: opacity > 0
        enabled: panelRoot.activePage === 1 && !panelRoot.wallpaperMenuOpen
        active: panelRoot.activePage === 1 || opacity > 0

        Behavior on x { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
        Behavior on opacity { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

        sourceComponent: Component {
            CalendarPage {
                id: calendarPageLayer
            }
        }
    }

    // Morph del botón "Fondos" hacia la topbar flotante del buscador de wallpapers
    MorphingMenuCard {
        id: morphingWallpaperCard
        panelRoot: panelRoot
        mainContentLayer: mainContentLayer
        z: elevated ? 24 : 5
        collapsedX: (panelRoot.wallpapersFromGrid ? panelRoot.wallpaperButtonGeom.x : panelRoot.topCenterOriginX) + mainContentLayer.x
        collapsedY: panelRoot.wallpapersFromGrid ? panelRoot.wallpaperButtonGeom.y : 16
        collapsedWidth: panelRoot.wallpapersFromGrid ? panelRoot.wallpaperButtonGeom.width : 45
        collapsedHeight: panelRoot.wallpapersFromGrid ? panelRoot.wallpaperButtonGeom.height : 4
        collapsedRadius: panelRoot.wallpapersFromGrid ? 16 : SidePanelConfig.effectiveCornerRadius
        expandedX: 12
        expandedY: 12
        expandedWidth: Math.max(240, panelRoot.width - 24)
        expandedHeight: (wallpaperSubmenuLoader.item && wallpaperSubmenuLoader.item.topBarHeight > 0)
            ? wallpaperSubmenuLoader.item.topBarHeight
            : 136
        expandedRadius: 16
        color: (menuOpen || animating) ? panelRoot.wallpaperTopBgColor : panelRoot.wifiOffColor
        contentTextColor: panelRoot.wifiOffTextColor
        fadeFromZero: !panelRoot.wallpapersFromGrid
        fadeOutToZeroOnClose: !panelRoot.wallpapersFromGrid
        keepVisibleWhenClosed: panelRoot.wallpapersFromGrid
        hasButtonContent: panelRoot.wallpapersFromGrid
        dynamicHeightSpring: true
        hideSurfaceWhenDetailReady: true
        detailMargins: 0

        buttonChildren: QuickSettingTile {
            anchors.fill: parent
            interactive: false
            hideWhenElevated: false
            animateColor: false
            compactMode: panelRoot.wallpapersCompactMode
            tileSpec: panelCatalog.getTileSpec("wallpapers")
        }
    }

    // SUBMENÚ SECRETO: BUSCADOR DE WALLPAPERS (abierto solo por atajo / IPC / tile "Fondos")
    Item {
        id: wallpaperSubmenuLayer
        z: 25
        anchors.fill: parent
        clip: true
        opacity: morphingWallpaperCard.detailViewItem.opacity
        visible: (morphingWallpaperCard.elevated || morphingWallpaperCard.animating) && opacity > 0
        enabled: panelRoot.wallpaperMenuOpen

        onVisibleChanged: {
            if (visible && panelRoot.wallpaperMenuOpen && wallpaperSubmenuLoader.item && typeof wallpaperSubmenuLoader.item.focusInput === "function") {
                wallpaperSubmenuLoader.item.focusInput();
            }
        }

        // Absorbe clics para que no pasen a capas inferiores
        MouseArea {
            anchors.fill: parent
            z: -1
            acceptedButtons: Qt.AllButtons
            hoverEnabled: true
            onPressed: (mouse) => { mouse.accepted = true }
            onReleased: (mouse) => { mouse.accepted = true }
            onClicked: (mouse) => { mouse.accepted = true }
        }

        Loader {
            id: wallpaperSubmenuLoader
            anchors.fill: parent
            active: morphingWallpaperCard.menuOpen || morphingWallpaperCard.animating
            asynchronous: false
            sourceComponent: Component {
                WallpaperSearcherContent {
                    onCloseRequested: panelRoot.closeWallpaperMenu()
                }
            }
            onLoaded: {
                if (item && typeof item.focusInput === "function" && panelRoot.wallpaperMenuOpen) {
                    Qt.callLater(function() {
                        if (item && panelRoot.wallpaperMenuOpen) item.focusInput()
                    })
                }
            }
        }
    }

    // Indicador de páginas (puntos abajo) & control scroll horizontal
    MouseArea {
        id: pageWheelArea
        anchors.fill: parent
        z: 1
        propagateComposedEvents: true
        onClicked: (mouse) => { mouse.accepted = false }
        onPressed: (mouse) => { mouse.accepted = false }
        onReleased: (mouse) => { mouse.accepted = false }
        onWheel: (wheel) => {
            if (panelRoot.anySubmenuOpen) {
                wheel.accepted = false
                return
            }
            var dx = wheel.angleDelta.x
            var dy = wheel.angleDelta.y

            if (Math.abs(dx) > Math.abs(dy) || (wheel.modifiers & Qt.ShiftModifier)) {
                var delta = Math.abs(dx) > Math.abs(dy) ? dx : dy
                if (delta < 0 && panelRoot.activePage === 0) {
                    panelRoot.activePage = 1
                    wheel.accepted = true
                } else if (delta > 0 && panelRoot.activePage === 1) {
                    panelRoot.activePage = 0
                    wheel.accepted = true
                } else {
                    wheel.accepted = false
                }
            } else {
                wheel.accepted = false
            }
        }
    }

    Row {
        id: pageDotsRow
        z: 30
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 8
        visible: !panelRoot.anySubmenuOpen && !wallpaperSubmenuLayer.visible

        Rectangle {
            width: panelRoot.activePage === 0 ? 18 : 7
            height: 7
            radius: 3.5
            color: panelRoot.activePage === 0 ? Theme.accent : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.35)
            Behavior on width { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Behavior on color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 200 } }
            MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: panelRoot.activePage = 0 }
        }

        Rectangle {
            width: panelRoot.activePage === 1 ? 18 : 7
            height: 7
            radius: 3.5
            color: panelRoot.activePage === 1 ? Theme.accent : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.35)
            Behavior on width { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Behavior on color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 200 } }
            MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: panelRoot.activePage = 1 }
        }
    }
}
