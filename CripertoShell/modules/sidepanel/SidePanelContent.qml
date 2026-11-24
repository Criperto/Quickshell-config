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

    QtObject {
        id: qsDragController

        property bool active: false
        property string dragKind: ""      // "tile" | "volume"
        property string tileId: ""
        property string sourceOrigin: ""  // "grid" | "pool"
        property int sourceRow: -1
        property int sourceIdx: -1
        property real pointerX: 0
        property real pointerY: 0
        property real grabOffsetX: 0
        property real grabOffsetY: 0
        property real ghostWidth: 160
        property real ghostHeight: 52
        property bool ghostCompact: false

        property string dropTargetZone: "" // "grid_row" | "grid_new_row" | "grid_volume_move" | "pool_remove" | "pool_blocked" | ""
        property int dropRow: -1
        property int dropSlot: -1
        property int dropNewRowIndex: -1

        function beginDrag(info) {
            if (!info) return;
            dragKind = info.kind || "tile";
            tileId = info.tileId || "";
            sourceOrigin = info.origin || "grid";
            sourceRow = (info.row !== undefined) ? info.row : -1;
            sourceIdx = (info.idx !== undefined) ? info.idx : -1;
            pointerX = info.panelX || 0;
            pointerY = info.panelY || 0;
            grabOffsetX = info.grabOffsetX || 0;
            grabOffsetY = info.grabOffsetY || 0;
            ghostWidth = info.width || 160;
            ghostHeight = info.height || 52;
            ghostCompact = !!info.compact;
            dropTargetZone = "";
            dropRow = -1;
            dropSlot = -1;
            dropNewRowIndex = -1;
            active = true;
            updateDrag(pointerX, pointerY);
        }

        function updateDrag(panelX, panelY) {
            if (!active) return;
            pointerX = panelX;
            pointerY = panelY;

            if (availPool && availPool.containsPanelPoint(panelX, panelY)) {
                if (sourceOrigin === "grid") {
                    dropTargetZone = (SidePanelConfig.activeItemsCount > 1) ? "pool_remove" : "pool_blocked";
                } else {
                    dropTargetZone = "";
                }
                dropRow = -1;
                dropSlot = -1;
                dropNewRowIndex = -1;
                return;
            }

            if (qs) {
                var hit = qs.hitTestDrop(panelX, panelY, dragKind, sourceOrigin, sourceRow);
                dropTargetZone = hit.zone || "";
                dropRow = (hit.row !== undefined) ? hit.row : -1;
                dropSlot = (hit.slot !== undefined) ? hit.slot : -1;
                dropNewRowIndex = (hit.newRowIdx !== undefined) ? hit.newRowIdx : -1;
            }
        }

        function endDrag(panelX, panelY) {
            if (!active) return;
            updateDrag(panelX, panelY);

            if (dropTargetZone === "pool_remove") {
                if (dragKind === "volume") {
                    SidePanelConfig.removeVolumeRow();
                } else {
                    SidePanelConfig.removeGridTile(sourceRow, sourceIdx);
                }
            } else if (dropTargetZone === "grid_row") {
                if (sourceOrigin === "pool") {
                    SidePanelConfig.insertTileInRow(dropRow, dropSlot, tileId);
                } else {
                    SidePanelConfig.moveGridTile(sourceRow, sourceIdx, dropRow, dropSlot, false);
                }
            } else if (dropTargetZone === "grid_new_row") {
                if (sourceOrigin === "pool") {
                    SidePanelConfig.insertNewRowWithTile(dropNewRowIndex, tileId);
                } else {
                    SidePanelConfig.moveGridTile(sourceRow, sourceIdx, dropNewRowIndex, 0, true);
                }
            } else if (dropTargetZone === "grid_volume_move") {
                if (sourceOrigin === "pool") {
                    SidePanelConfig.addVolumeRow(dropNewRowIndex);
                } else if (sourceRow >= 0) {
                    var targetIdx = dropNewRowIndex > sourceRow ? (dropNewRowIndex - 1) : dropNewRowIndex;
                    SidePanelConfig.moveRow(sourceRow, targetIdx);
                }
            }

            cancelDrag();
        }

        function cancelDrag() {
            active = false;
            dragKind = "";
            tileId = "";
            sourceOrigin = "";
            sourceRow = -1;
            sourceIdx = -1;
            dropTargetZone = "";
            dropRow = -1;
            dropSlot = -1;
            dropNewRowIndex = -1;
        }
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
    readonly property bool trayMenuOpen: morphingTrayCard.menuOpen
    property var  trayButtonGeom: ({ x: topCenterOriginX, y: 16, width: 45, height: 4 })
    property bool trayFromGrid: false
    property bool trayCompactMode: false
    readonly property bool morphingTrayCardElevated: morphingTrayCard.elevated
    property bool wallpaperMenuOpen: false
    readonly property bool anySubmenuOpen: wifiMenuOpen || btMenuOpen || volMenuOpen || privacyMenuOpen || recordingMenuOpen || trayMenuOpen || wallpaperMenuOpen
    readonly property bool isNormalMenuVisible: visible && activePage === 0 && !wifiMenuOpen && !btMenuOpen && !volMenuOpen && !recordingMenuOpen && !wallpaperMenuOpen && !(trayMenuOpen && trayDetailView && trayDetailView.currentApp !== null)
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
    readonly property real mainContentTargetOpacity: (panelRoot.wallpaperMenuOpen || (panelRoot.trayMenuOpen && trayDetailView && trayDetailView.currentApp !== null)) ? 0 : (panelRoot.activePage === 0 ? 1 : 0)

    property real topSectionHeight: 220
    property var  privacyGeom: ({ x: 16, y: 16, width: panelRoot.width - 32, height: 220 })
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
    readonly property bool isFloatingMode: SidePanelConfig.styleMode === "floating" && SidePanelConfig.effectiveMargin > 0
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
    
    function refreshTileGeom(tileId) {
        if (panelRoot.activePage !== 0 || !qs) return;
        if (tileId === "wifi" && !morphingWifiCard.menuOpen && !morphingWifiCard.animating) {
            var wInfo = qs.getTileMountInfo("wifi");
            if (wInfo) {
                panelRoot.wifiButtonGeom = { x: wInfo.x, y: wInfo.y, width: wInfo.width, height: wInfo.height };
                panelRoot.wifiCompactMode = wInfo.compact;
                panelRoot.wifiFromGrid = true;
            } else {
                panelRoot.wifiFromGrid = false;
            }
        } else if (tileId === "bluetooth" && !morphingBtCard.menuOpen && !morphingBtCard.animating) {
            var bInfo = qs.getTileMountInfo("bluetooth");
            if (bInfo) {
                panelRoot.btButtonGeom = { x: bInfo.x, y: bInfo.y, width: bInfo.width, height: bInfo.height };
                panelRoot.btCompactMode = bInfo.compact;
                panelRoot.btFromGrid = true;
            } else {
                panelRoot.btFromGrid = false;
            }
        } else if (tileId === "recording" && !morphingRecordCard.menuOpen && !morphingRecordCard.animating) {
            var rInfo = qs.getTileMountInfo("recording");
            if (rInfo) {
                panelRoot.recordingButtonGeom = { x: rInfo.x, y: rInfo.y, width: rInfo.width, height: rInfo.height };
                panelRoot.recordingCompactMode = rInfo.compact;
                panelRoot.recordingFromGrid = true;
            } else {
                panelRoot.recordingFromGrid = false;
            }
        } else if (tileId === "tray" && !morphingTrayCard.menuOpen && !morphingTrayCard.animating) {
            var tInfo = qs.getTileMountInfo("tray");
            if (tInfo) {
                panelRoot.trayButtonGeom = { x: tInfo.x, y: tInfo.y, width: tInfo.width, height: tInfo.height };
                panelRoot.trayCompactMode = tInfo.compact;
                panelRoot.trayFromGrid = true;
            } else {
                panelRoot.trayFromGrid = false;
            }
        }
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
        if (cleanName === "wifi") {
            var w = qs ? qs.getTileMountInfo("wifi") : null;
            if (w) {
                panelRoot.wifiButtonGeom = { x: w.x, y: w.y, width: w.width, height: w.height };
                panelRoot.wifiCompactMode = w.compact;
                panelRoot.wifiFromGrid = true;
            } else {
                panelRoot.wifiButtonGeom = { x: panelRoot.topCenterOriginX, y: 16, width: 45, height: 4 };
                panelRoot.wifiCompactMode = false;
                panelRoot.wifiFromGrid = false;
            }
        } else if (cleanName === "bt") {
            var b = qs ? qs.getTileMountInfo("bluetooth") : null;
            if (b) {
                panelRoot.btButtonGeom = { x: b.x, y: b.y, width: b.width, height: b.height };
                panelRoot.btCompactMode = b.compact;
                panelRoot.btFromGrid = true;
            } else {
                panelRoot.btButtonGeom = { x: panelRoot.topCenterOriginX, y: 16, width: 45, height: 4 };
                panelRoot.btCompactMode = false;
                panelRoot.btFromGrid = false;
            }
        } else if (cleanName === "vol") {
            var v = qs ? qs.getVolumeChevronMountInfo() : null;
            if (v) {
                panelRoot.volButtonGeom = v;
                panelRoot.volFromGrid = true;
            } else {
                panelRoot.volButtonGeom = { x: panelRoot.topCenterOriginX, y: 16, width: 45, height: 4 };
                panelRoot.volFromGrid = false;
            }
        } else if (cleanName === "recording") {
            var r = qs ? qs.getTileMountInfo("recording") : null;
            if (r) {
                panelRoot.recordingButtonGeom = { x: r.x, y: r.y, width: r.width, height: r.height };
                panelRoot.recordingCompactMode = r.compact;
                panelRoot.recordingFromGrid = true;
            } else {
                panelRoot.recordingButtonGeom = { x: panelRoot.topCenterOriginX, y: 16, width: 45, height: 4 };
                panelRoot.recordingCompactMode = false;
                panelRoot.recordingFromGrid = false;
            }
        } else if (cleanName === "tray") {
            var t = qs ? qs.getTileMountInfo("tray") : null;
            if (t) {
                panelRoot.trayButtonGeom = { x: t.x, y: t.y, width: t.width, height: t.height };
                panelRoot.trayCompactMode = t.compact;
                panelRoot.trayFromGrid = true;
            } else {
                panelRoot.trayButtonGeom = { x: panelRoot.topCenterOriginX, y: 16, width: 45, height: 4 };
                panelRoot.trayCompactMode = false;
                panelRoot.trayFromGrid = false;
            }
        } else if (cleanName === "privacy") {
            updatePrivacyGeom();
        }
    }
    
    function updatePrivacyGeom() {
        if (panelRoot.activePage !== 0) return
        var detailH = (morphingPrivacyCard && morphingPrivacyCard.detailViewItem && morphingPrivacyCard.detailViewItem.implicitHeight > 0)
            ? morphingPrivacyCard.detailViewItem.implicitHeight
            : 0
        var h = Math.max(panelRoot.topSectionHeight, detailH)
        panelRoot.privacyGeom = {
            x: 16,
            y: 16,
            width: Math.max(300, panelRoot.width - 32),
            height: h
        }
    }

    function _normalizeMenuName(name) {
        var clean = (name || "").toString().toLowerCase().trim()
        if (clean === "systemtray" || clean === "bandeja") return "tray"
        if (clean === "bluetooth") return "bt"
        if (clean === "volume" || clean === "audio" || clean === "sound" || clean === "mixer") return "vol"
        if (clean === "grabacion" || clean === "rec") return "recording"
        if (clean === "privacidad") return "privacy"
        if (clean === "network" || clean === "red") return "wifi"
        return clean
    }

    function _morphCardsMap() {
        return {
            wifi: morphingWifiCard,
            bt: morphingBtCard,
            vol: morphingVolCard,
            recording: morphingRecordCard,
            privacy: morphingPrivacyCard,
            tray: morphingTrayCard
        }
    }

    function closeAllMorphMenus(exceptName) {
        var clean = _normalizeMenuName(exceptName)
        var cards = _morphCardsMap()
        for (var key in cards) {
            if (clean !== key && cards[key].menuOpen)
                cards[key].close()
        }
        if (clean !== "wallpapers" && wallpaperMenuOpen) closeWallpaperMenu()
    }

    function openMorphMenu(name) {
        var clean = _normalizeMenuName(name)
        var cards = _morphCardsMap()
        var card = cards[clean]
        if (!card || card.menuOpen) return

        resetSubmenus()
        _syncMenuOrigin(clean)
        card.open()
    }

    function closeWifiMenu() { morphingWifiCard.close() }
    function closeBtMenu() { morphingBtCard.close() }
    function closeVolMenu() { morphingVolCard.close() }
    function closeRecordingMenu() { morphingRecordCard.close() }
    function closePrivacyMenu() { morphingPrivacyCard.close() }
    function closeTrayMenu() { morphingTrayCard.close() }

    function openWallpaperMenu(provider) {
        var prov = (provider !== undefined && provider !== null) ? provider.toString().trim() : "";
        if (wallpaperMenuOpen) {
            if (prov !== "") BooruService.openWithProvider(prov);
            if (wallpaperSubmenuLoader.item && typeof wallpaperSubmenuLoader.item.focusInput === "function") {
                wallpaperSubmenuLoader.item.focusInput();
            }
            return;
        }
        resetSubmenus();
        wallpaperMenuOpen = true;
        mainContentLayer.opacity = 0;
        mainContentLayer.enabled = false;
        BooruService.openWithProvider(prov);
        if (wallpaperSubmenuLoader.item && typeof wallpaperSubmenuLoader.item.focusInput === "function") {
            Qt.callLater(function() {
                if (wallpaperSubmenuLoader.item && panelRoot.wallpaperMenuOpen) {
                    wallpaperSubmenuLoader.item.focusInput();
                }
            });
        }
    }

    function closeWallpaperMenu() {
        if (!wallpaperMenuOpen) return;
        wallpaperMenuOpen = false;
        if (qs) qs.editMode = false;
        mainContentLayer.opacity = Qt.binding(function() { return panelRoot.mainContentTargetOpacity; });
        mainContentLayer.enabled = true;
    }

    function snapFinishAllCloseAnims() {
        var cards = [morphingWifiCard, morphingBtCard, morphingVolCard, morphingPrivacyCard, morphingRecordCard, morphingTrayCard]
        for (var i = 0; i < cards.length; i++)
            cards[i].snapFinishClose()
    }

    function resetSubmenus() {
        var cards = [morphingWifiCard, morphingBtCard, morphingVolCard, morphingPrivacyCard, morphingRecordCard, morphingTrayCard]
        for (var i = 0; i < cards.length; i++)
            cards[i].resetState()

        wallpaperMenuOpen = false;
        if (qs) qs.editMode = false;
        mainContentLayer.opacity = Qt.binding(function() { return panelRoot.mainContentTargetOpacity; });
        mainContentLayer.enabled = true;
        topSectionGroup.opacity = 1;
        activePage = 0;
    }

    Timer {
        id: pageSwitchSubmenuTimer
        interval: 280
        repeat: false
        property string pendingSubmenu: ""
        onTriggered: openMorphMenu(_normalizeMenuName(pendingSubmenu))
    }

    function openSubmenuByName(name, param) {
        if (!name) return
        var clean = name.toString().toLowerCase().trim()
        if (clean === "wallpapers" || clean === "wallpaper" || clean === "fondos" || clean === "wallpaper_searcher" || clean === "wallhaven" || clean === "booru") {
            openWallpaperMenu(param || "")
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
            pageSwitchSubmenuTimer.restart()
            return
        }
        openMorphMenu(_normalizeMenuName(clean))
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
        enabled: panelRoot.activePage === 0 && !wifiMenuOpen && !btMenuOpen && !volMenuOpen && !recordingMenuOpen && !wallpaperMenuOpen && !(trayMenuOpen && trayDetailView.currentApp !== null)

        Behavior on x {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
        }
        Behavior on opacity {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 16

            ColumnLayout {
                id: topSectionGroup
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                spacing: 16
                visible: !panelRoot.privacyMenuOpen

                onImplicitHeightChanged: {
                    if (implicitHeight > 0 && !panelRoot.privacyMenuOpen) {
                        panelRoot.topSectionHeight = implicitHeight
                        panelRoot.updatePrivacyGeom()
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

            // Placeholder para calcular geometría dinámica del submenú de Privacidad
            Item {
                id: privacySpacePlaceholder
                Layout.fillWidth: true
                visible: panelRoot.privacyMenuOpen
                implicitHeight: visible ? panelRoot.privacyGeom.height : 0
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

    // Capa flotante sin clipping para el elemento arrastrado entre la grilla y el cajón inferior
    Item {
        id: dragGhostOverlay
        anchors.fill: parent
        z: 60
        visible: qsDragController.active

        QuickSettingTile {
            visible: qsDragController.active && qsDragController.dragKind === "tile"
            x: qsDragController.pointerX - qsDragController.grabOffsetX
            y: qsDragController.pointerY - qsDragController.grabOffsetY
            width: qsDragController.ghostWidth
            height: qsDragController.ghostHeight
            scale: 1.04
            compactMode: qsDragController.ghostCompact
            interactive: false
            editMode: false
            hideWhenElevated: false
            animateColor: false
            tileSpec: (qsDragController.active && qsDragController.dragKind === "tile")
                ? panelCatalog.getTileSpec(qsDragController.tileId)
                : null

            layer.enabled: visible && !GamemodeService.gamemodeActive
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#99000000"
                shadowBlur: 0.7
                shadowVerticalOffset: 6
            }
        }

        Rectangle {
            visible: qsDragController.active && qsDragController.dragKind === "volume"
            x: qsDragController.pointerX - qsDragController.grabOffsetX
            y: qsDragController.pointerY - qsDragController.grabOffsetY
            width: qsDragController.ghostWidth
            height: qsDragController.ghostHeight
            radius: 16
            scale: 1.02
            color: panelRoot.wifiOffColor

            layer.enabled: visible && !GamemodeService.gamemodeActive
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#99000000"
                shadowBlur: 0.7
                shadowVerticalOffset: 6
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 10
                Image {
                    width: 18; height: 18
                    source: Theme.iconsPath + "audio-volume-high.svg"
                    sourceSize: Qt.size(18, 18)
                    layer.enabled: visible && !GamemodeService.gamemodeActive
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.readableOn(Theme.accent, panelRoot.wifiOffColor, 4.0) }
                }
                Rectangle {
                    Layout.fillWidth: true
                    height: 8
                    radius: 4
                    color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.25)
                    Rectangle {
                        width: parent.width * 0.65
                        height: parent.height
                        radius: 4
                        color: Theme.accent
                    }
                }
                Image {
                    width: 16; height: 16
                    source: Theme.iconsPath + "chevron-right.svg"
                    sourceSize: Qt.size(16, 16)
                    layer.enabled: visible && !GamemodeService.gamemodeActive
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.readableOn(Theme.accent, panelRoot.wifiOffColor, 4.0) }
                }
            }
        }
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
        fadeFromZero: !panelRoot.wifiFromGrid
        fadeOutToZeroOnClose: !panelRoot.wifiFromGrid
        keepVisibleWhenClosed: panelRoot.wifiFromGrid
        hasButtonContent: panelRoot.wifiFromGrid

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
        fadeFromZero: !panelRoot.btFromGrid
        fadeOutToZeroOnClose: !panelRoot.btFromGrid
        keepVisibleWhenClosed: panelRoot.btFromGrid
        hasButtonContent: panelRoot.btFromGrid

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
        expandedHeight: panelRoot.privacyGeom.height
        fadeFromZero: true
        fadeOutToZeroOnClose: true
        fadeMainLayer: false
        disableMainLayerOnOpen: false
        restoreMainLayerOnClose: false
        dynamicHeightSpring: true
        absorbClicks: true
        detailMargins: 0
        color: PrivacyState.sshActive ? "#FF8C00" : "#3DDC84"

        detailViewItem.implicitHeight: privacyLoader.item ? privacyLoader.item.implicitHeight : 0
        Connections {
            target: morphingPrivacyCard.detailViewItem
            function onImplicitHeightChanged() {
                if (panelRoot.privacyMenuOpen)
                    panelRoot.updatePrivacyGeom()
            }
        }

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
        expandedHeight: trayDetailView.currentApp !== null ? Math.max(400, panelRoot.height - 32) : Math.max(panelRoot.topSectionHeight, 220)
        fadeFromZero: !panelRoot.trayFromGrid
        fadeOutToZeroOnClose: !panelRoot.trayFromGrid
        fadeTopSection: true
        mainLayerOpacityOnOpen: trayDetailView.currentApp !== null ? 0 : 1
        disableMainLayerOnOpen: trayDetailView.currentApp !== null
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
            if (trayDetailView.resetView)
                trayDetailView.resetView()
        }

        Connections {
            target: trayDetailView
            function onCurrentAppChanged() {
                if (panelRoot.trayMenuOpen && !morphingTrayCard.animating)
                    mainContentLayer.opacity = trayDetailView.currentApp !== null ? 0 : 1
            }
        }

        detailChildren: SystemTraySubmenu {
            id: trayDetailView
            anchors.fill: parent
            panelRoot: hostPanel
            morphingCard: morphingTrayCard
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
        expandedHeight: Math.max(panelRoot.topSectionHeight, 210)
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

    // Capa página 2: reloj y calendario
    CalendarPage {
        id: calendarPageLayer
        z: 10
        x: panelRoot.activePage === 1 ? 16 : 16 + 60
        y: 16
        width: parent.width - 32
        height: parent.height - 44
        opacity: (panelRoot.activePage === 1 && !panelRoot.wallpaperMenuOpen) ? 1 : 0
        visible: opacity > 0
        enabled: panelRoot.activePage === 1 && !panelRoot.wallpaperMenuOpen

        Behavior on x { enabled: Theme.animationsEnabled; NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
        Behavior on opacity { enabled: Theme.animationsEnabled; NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
    }

    // SUBMENÚ SECRETO: BUSCADOR DE WALLPAPERS (abierto solo por atajo / IPC)
    Item {
        id: wallpaperSubmenuLayer
        z: 25
        anchors.fill: parent
        clip: true
        opacity: panelRoot.wallpaperMenuOpen ? 1 : 0
        visible: opacity > 0
        enabled: panelRoot.wallpaperMenuOpen

        Behavior on opacity {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }

        // Absorbe clics para que no pasen a capas inferiores
        MouseArea {
            anchors.fill: parent
            z: -1
            onClicked: (mouse) => { mouse.accepted = true }
        }

        Loader {
            id: wallpaperSubmenuLoader
            anchors.fill: parent
            active: panelRoot.wallpaperMenuOpen || wallpaperSubmenuLayer.opacity > 0
            asynchronous: false
            sourceComponent: Component {
                WallpaperSearcherContent {
                    onCloseRequested: panelRoot.closeWallpaperMenu()
                }
            }
            onLoaded: {
                if (item && typeof item.focusInput === "function") {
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
        visible: !panelRoot.anySubmenuOpen

        Rectangle {
            width: panelRoot.activePage === 0 ? 18 : 7
            height: 7
            radius: 3.5
            color: panelRoot.activePage === 0 ? Theme.accent : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.35)
            Behavior on width { enabled: Theme.animationsEnabled; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 200 } }
            MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: panelRoot.activePage = 0 }
        }

        Rectangle {
            width: panelRoot.activePage === 1 ? 18 : 7
            height: 7
            radius: 3.5
            color: panelRoot.activePage === 1 ? Theme.accent : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.35)
            Behavior on width { enabled: Theme.animationsEnabled; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 200 } }
            MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: panelRoot.activePage = 1 }
        }
    }
}
