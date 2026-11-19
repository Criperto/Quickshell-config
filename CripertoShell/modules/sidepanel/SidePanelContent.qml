// ─────────────────────────────────────────────────────────────────────────────
// SidePanelContent.qml — Contenido principal del nuevo Side Panel
// ─────────────────────────────────────────────────────────────────────────────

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
        } else if (panelRoot.activePage !== 0) {
            panelRoot.activePage = 0;
            event.accepted = true;
        } else {
            panelRoot.closeRequested();
            event.accepted = true;
        }
    }

    Component.onCompleted: NotificationStore.markAllRead()
    onVisibleChanged: if (visible) NotificationStore.markAllRead()

    property bool wifiMenuOpen: false
    property var  wifiButtonGeom: ({ x: 16, y: 100, width: 184, height: 52 })
    property bool btMenuOpen: false
    property var  btButtonGeom: ({ x: 200, y: 100, width: 184, height: 52 })
    property bool morphingBtCardElevated: false
    readonly property color btOnColor: Theme.accent
    readonly property color activeBtColor: btEnabled ? btOnColor : wifiOffColor

    property bool volMenuOpen: false
    property var  volButtonGeom: ({ x: 260, y: 160, width: 38, height: 38 })
    property bool morphingVolCardElevated: false
    readonly property color activeVolColor: wifiOffColor

    property bool privacyMenuOpen: false
    property bool trayMenuOpen: false
    property bool morphingTrayCardElevated: false
    property bool wallpaperMenuOpen: false
    readonly property bool anySubmenuOpen: wifiMenuOpen || btMenuOpen || volMenuOpen || privacyMenuOpen || recordingMenuOpen || trayMenuOpen || wallpaperMenuOpen
    readonly property real mainContentTargetOpacity: (panelRoot.wallpaperMenuOpen || (panelRoot.trayMenuOpen && trayDetailView && trayDetailView.currentApp !== null)) ? 0 : (panelRoot.activePage === 0 ? 1 : 0)

    property real topSectionHeight: 220
    property var  privacyGeom: ({ x: 16, y: 16, width: panelRoot.width - 32, height: 220 })
    property bool morphingPrivacyCardElevated: false

    // ── LUZ NOCTURNA / HYPRSUNSET SYNCHRONIZATION ──────────────────────────
    property var currentTime: new Date()
    Timer {
        interval: 5000
        running: panelRoot.visible && (panelRoot.Window.window ? panelRoot.Window.window.visible : false)
        repeat: true
        onTriggered: panelRoot.currentTime = new Date()
    }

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
    property bool recordingMenuOpen: false
    property var  recordingButtonGeom: ({ x: 200, y: 160, width: 184, height: 52 })
    property bool morphingRecordCardElevated: false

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

    // ── FONDO GENERAL DEL PANEL ──────────────────────────────────────────────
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
    property bool morphingCardElevated: false

    Process {
        id: toggleWifiRadioProc
        command: ["/bin/sh", "-c", "echo"]
        running: false
        Component.onDestruction: running = false
    }

    function toggleWifiRadio() {
        var newState = !WifiState.wifiEnabled
        WifiState.wifiEnabled = newState
        toggleWifiRadioProc.command = ["/bin/sh", "-c", newState ? "exec nmcli radio wifi on 2>&1" : "exec nmcli radio wifi off 2>&1"]
        toggleWifiRadioProc.running = false
        toggleWifiRadioProc.running = true
    }

    // ─────────────────────────────────────────────────────────────────────────
    // DEDUPLICATED MENU FUNCTIONS
    // ─────────────────────────────────────────────────────────────────────────
    
    function updateButtonGeom(button, geomProp) {
        if (panelRoot.activePage !== 0) return;
        if (typeof button === "undefined" || !button || !panelRoot) return;
        var pt = button.mapToItem(panelRoot, 0, 0);
        if (pt && button.width > 0) {
            panelRoot[geomProp] = {
                x: pt.x,
                y: pt.y,
                width: button.width,
                height: button.height
            };
        }
    }
    
    function updatePrivacyGeom() {
        if (panelRoot.activePage !== 0) return
        var h = Math.max(panelRoot.topSectionHeight, (privacyDetailView && privacyDetailView.implicitHeight > 0) ? privacyDetailView.implicitHeight : 0)
        panelRoot.privacyGeom = {
            x: 16,
            y: 16,
            width: Math.max(300, panelRoot.width - 32),
            height: h
        }
    }

    function closeAllMorphMenus(exceptName) {
        var clean = (exceptName || "").toString().toLowerCase().trim();
        if (clean === "systemtray") clean = "tray";
        if (clean === "bluetooth") clean = "bt";
        if (clean === "volume" || clean === "audio" || clean === "sound" || clean === "mixer") clean = "vol";
        if (clean === "grabacion" || clean === "rec") clean = "recording";
        if (clean === "privacidad") clean = "privacy";

        if (clean !== "wifi" && wifiMenuOpen) closeWifiMenu();
        if (clean !== "bt" && btMenuOpen) closeBtMenu();
        if (clean !== "vol" && volMenuOpen) closeVolMenu();
        if (clean !== "recording" && recordingMenuOpen) closeRecordingMenu();
        if (clean !== "privacy" && privacyMenuOpen) closePrivacyMenu();
        if (clean !== "tray" && trayMenuOpen) closeTrayMenu();
        if (clean !== "wallpapers" && wallpaperMenuOpen) closeWallpaperMenu();
    }

    function openMorphMenu(name) {
        var clean = (name || "").toString().toLowerCase().trim();
        if (clean === "systemtray") clean = "tray";
        if (clean === "bluetooth") clean = "bt";
        if (clean === "volume" || clean === "audio" || clean === "sound" || clean === "mixer") clean = "vol";
        if (clean === "grabacion" || clean === "rec") clean = "recording";
        if (clean === "privacidad") clean = "privacy";

        var menuOpenProp = clean + "MenuOpen";
        if (panelRoot[menuOpenProp]) return;

        resetSubmenus();
        
        if (clean === "wifi") {
            updateButtonGeom(qs.wifiButton, "wifiButtonGeom");
            wifiMenuOpen = true; morphingCardElevated = true;
            closeWifiMenuAnim.stop();
            morphingWifiCard.x = wifiButtonGeom.x; morphingWifiCard.y = wifiButtonGeom.y;
            morphingWifiCard.width = wifiButtonGeom.width; morphingWifiCard.height = wifiButtonGeom.height;
            morphingWifiCard.radius = 16;
            mainContentLayer.enabled = false; morphingWifiCard.visible = true;
            openWifiMenuAnim.restart();
        } else if (clean === "bt") {
            updateButtonGeom(qs.btButton, "btButtonGeom");
            btMenuOpen = true; morphingBtCardElevated = true;
            closeBtMenuAnim.stop();
            morphingBtCard.x = btButtonGeom.x; morphingBtCard.y = btButtonGeom.y;
            morphingBtCard.width = btButtonGeom.width; morphingBtCard.height = btButtonGeom.height;
            morphingBtCard.radius = 16;
            mainContentLayer.enabled = false; morphingBtCard.visible = true;
            openBtMenuAnim.restart();
        } else if (clean === "vol") {
            updateButtonGeom(qs.volChevronBtn, "volButtonGeom");
            volMenuOpen = true; morphingVolCardElevated = true;
            closeVolMenuAnim.stop();
            morphingVolCard.x = volButtonGeom.x; morphingVolCard.y = volButtonGeom.y;
            morphingVolCard.width = volButtonGeom.width; morphingVolCard.height = volButtonGeom.height;
            morphingVolCard.radius = 14;
            mainContentLayer.enabled = false; morphingVolCard.visible = true;
            openVolMenuAnim.restart();
        } else if (clean === "recording") {
            updateButtonGeom(qs.recordingButton, "recordingButtonGeom");
            recordingMenuOpen = true; morphingRecordCardElevated = true;
            closeRecordingMenuAnim.stop();
            morphingRecordCard.x = recordingButtonGeom.x; morphingRecordCard.y = recordingButtonGeom.y;
            morphingRecordCard.width = recordingButtonGeom.width; morphingRecordCard.height = recordingButtonGeom.height;
            morphingRecordCard.radius = 16; morphingRecordCard.opacity = 1;
            morphingRecordCard.visible = true;
            openRecordingMenuAnim.restart();
        } else if (clean === "privacy") {
            privacyMenuOpen = true; morphingPrivacyCardElevated = true;
            updatePrivacyGeom();
            closePrivacyMenuAnim.stop();
            morphingPrivacyCard.x = panelRoot.topCenterOriginX; morphingPrivacyCard.y = 16;
            morphingPrivacyCard.width = 45; morphingPrivacyCard.height = 4;
            morphingPrivacyCard.radius = SidePanelConfig.effectiveCornerRadius; morphingPrivacyCard.opacity = 0;
            morphingPrivacyCard.visible = true;
            openPrivacyMenuAnim.restart();
        } else if (clean === "tray") {
            trayMenuOpen = true; morphingTrayCardElevated = true;
            closeTrayMenuAnim.stop();
            morphingTrayCard.x = panelRoot.topCenterOriginX; morphingTrayCard.y = 16;
            morphingTrayCard.width = 45; morphingTrayCard.height = 4;
            morphingTrayCard.radius = SidePanelConfig.effectiveCornerRadius; morphingTrayCard.opacity = 0;
            morphingTrayCard.visible = true;
            openTrayMenuAnim.restart();
        }
    }

    function closeWifiMenu() { if (wifiMenuOpen) { wifiMenuOpen = false; openWifiMenuAnim.stop(); closeWifiMenuAnim.restart(); } }
    function closeBtMenu() { if (btMenuOpen) { btMenuOpen = false; openBtMenuAnim.stop(); closeBtMenuAnim.restart(); } }
    function closeVolMenu() { if (volMenuOpen) { volMenuOpen = false; openVolMenuAnim.stop(); closeVolMenuAnim.restart(); } }
    function closeRecordingMenu() { if (recordingMenuOpen) { recordingMenuOpen = false; openRecordingMenuAnim.stop(); closeRecordingMenuAnim.restart(); } }
    function closePrivacyMenu() { if (privacyMenuOpen) { privacyMenuOpen = false; openPrivacyMenuAnim.stop(); closePrivacyMenuAnim.restart(); } }
    function closeTrayMenu() { if (trayMenuOpen) { trayMenuOpen = false; openTrayMenuAnim.stop(); closeTrayMenuAnim.restart(); } }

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
        mainContentLayer.opacity = Qt.binding(function() { return panelRoot.mainContentTargetOpacity; });
        mainContentLayer.enabled = true;
    }

    function snapFinishAllCloseAnims() {
        var configs = [
            { closeAnim: closeWifiMenuAnim, detailView: wifiDetailView, btnContent: wifiCardBtnContent, menuOpenProp: 'wifiMenuOpen', elevatedProp: 'morphingCardElevated', morphingCard: null },
            { closeAnim: closeBtMenuAnim, detailView: btDetailView, btnContent: btCardBtnContent, menuOpenProp: 'btMenuOpen', elevatedProp: 'morphingBtCardElevated', morphingCard: null },
            { closeAnim: closeVolMenuAnim, detailView: volDetailView, btnContent: volCardBtnContent, menuOpenProp: 'volMenuOpen', elevatedProp: 'morphingVolCardElevated', morphingCard: null },
            { closeAnim: closePrivacyMenuAnim, detailView: privacyDetailView, btnContent: null, menuOpenProp: 'privacyMenuOpen', elevatedProp: 'morphingPrivacyCardElevated', morphingCard: morphingPrivacyCard },
            { closeAnim: closeRecordingMenuAnim, detailView: recordingDetailView, btnContent: recordingCardBtnContent, menuOpenProp: 'recordingMenuOpen', elevatedProp: 'morphingRecordCardElevated', morphingCard: morphingRecordCard },
            { closeAnim: closeTrayMenuAnim, detailView: trayDetailView, btnContent: null, menuOpenProp: 'trayMenuOpen', elevatedProp: 'morphingTrayCardElevated', morphingCard: morphingTrayCard }
        ];

        for (var i = 0; i < configs.length; i++) {
            var cfg = configs[i];
            if (cfg.closeAnim && cfg.closeAnim.running) {
                cfg.closeAnim.stop();
                if (cfg.detailView) {
                    cfg.detailView.visible = false;
                    cfg.detailView.enabled = false;
                }
                if (cfg.btnContent) cfg.btnContent.opacity = 1;
                if (cfg.morphingCard) {
                    cfg.morphingCard.opacity = 0;
                    cfg.morphingCard.visible = false;
                }
                panelRoot[cfg.menuOpenProp] = false;
                panelRoot[cfg.elevatedProp] = false;
            }
        }
    }

    function resetSubmenus() {
        var configs = [
            { openAnim: openWifiMenuAnim, closeAnim: closeWifiMenuAnim, menuOpenProp: 'wifiMenuOpen', elevatedProp: 'morphingCardElevated', detailView: wifiDetailView, btnContent: wifiCardBtnContent, morphingCard: morphingWifiCard, geomProp: 'wifiButtonGeom', radius: 16, defaultX: null, defaultY: null, defaultW: null, defaultH: null, usesOpacity: false },
            { openAnim: openBtMenuAnim, closeAnim: closeBtMenuAnim, menuOpenProp: 'btMenuOpen', elevatedProp: 'morphingBtCardElevated', detailView: btDetailView, btnContent: btCardBtnContent, morphingCard: morphingBtCard, geomProp: 'btButtonGeom', radius: 16, defaultX: null, defaultY: null, defaultW: null, defaultH: null, usesOpacity: false },
            { openAnim: openVolMenuAnim, closeAnim: closeVolMenuAnim, menuOpenProp: 'volMenuOpen', elevatedProp: 'morphingVolCardElevated', detailView: volDetailView, btnContent: volCardBtnContent, morphingCard: morphingVolCard, geomProp: 'volButtonGeom', radius: 14, defaultX: null, defaultY: null, defaultW: null, defaultH: null, usesOpacity: false },
            { openAnim: openPrivacyMenuAnim, closeAnim: closePrivacyMenuAnim, menuOpenProp: 'privacyMenuOpen', elevatedProp: 'morphingPrivacyCardElevated', detailView: privacyDetailView, btnContent: null, morphingCard: morphingPrivacyCard, geomProp: null, radius: SidePanelConfig.effectiveCornerRadius, defaultX: panelRoot.topCenterOriginX, defaultY: 16, defaultW: 45, defaultH: 4, usesOpacity: true },
            { openAnim: openRecordingMenuAnim, closeAnim: closeRecordingMenuAnim, menuOpenProp: 'recordingMenuOpen', elevatedProp: 'morphingRecordCardElevated', detailView: recordingDetailView, btnContent: recordingCardBtnContent, morphingCard: morphingRecordCard, geomProp: 'recordingButtonGeom', radius: 16, defaultX: null, defaultY: null, defaultW: null, defaultH: null, usesOpacity: true },
            { openAnim: openTrayMenuAnim, closeAnim: closeTrayMenuAnim, menuOpenProp: 'trayMenuOpen', elevatedProp: 'morphingTrayCardElevated', detailView: trayDetailView, btnContent: null, morphingCard: morphingTrayCard, geomProp: null, radius: SidePanelConfig.effectiveCornerRadius, defaultX: panelRoot.topCenterOriginX, defaultY: 16, defaultW: 45, defaultH: 4, usesOpacity: true }
        ];

        for (var i = 0; i < configs.length; i++) {
            var cfg = configs[i];
            if (cfg.openAnim) cfg.openAnim.stop();
            if (cfg.closeAnim) cfg.closeAnim.stop();
            
            panelRoot[cfg.menuOpenProp] = false;
            panelRoot[cfg.elevatedProp] = false;
            
            if (cfg.detailView) {
                cfg.detailView.opacity = 0;
                cfg.detailView.visible = false;
                cfg.detailView.enabled = false;
            }
            
            if (cfg.btnContent) cfg.btnContent.opacity = 1;
            
            if (cfg.morphingCard) {
                if (cfg.usesOpacity) {
                    cfg.morphingCard.opacity = 0;
                    cfg.morphingCard.visible = false;
                } else {
                    cfg.morphingCard.visible = true;
                }
                
                var targetGeom = cfg.geomProp ? panelRoot[cfg.geomProp] : { x: cfg.defaultX, y: cfg.defaultY, width: cfg.defaultW, height: cfg.defaultH };
                cfg.morphingCard.x = targetGeom.x;
                cfg.morphingCard.y = targetGeom.y;
                cfg.morphingCard.width = targetGeom.width;
                cfg.morphingCard.height = targetGeom.height;
                cfg.morphingCard.radius = cfg.radius;
            }
        }

        wallpaperMenuOpen = false;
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
        onTriggered: {
            var clean = pendingSubmenu
            if (clean === "wifi" || clean === "network" || clean === "red") {
                openMorphMenu("wifi")
            } else if (clean === "bluetooth" || clean === "bt") {
                openMorphMenu("bt")
            } else if (clean === "volume" || clean === "audio" || clean === "sound" || clean === "vol" || clean === "mixer") {
                openMorphMenu("vol")
            } else if (clean === "privacy" || clean === "privacidad") {
                openMorphMenu("privacy")
            } else if (clean === "recording" || clean === "grabacion" || clean === "rec") {
                openMorphMenu("recording")
            } else if (clean === "tray" || clean === "systemtray" || clean === "bandeja") {
                openMorphMenu("tray")
            }
        }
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
        if (clean === "wifi" || clean === "network" || clean === "red") {
            openMorphMenu("wifi")
        } else if (clean === "bluetooth" || clean === "bt") {
            openMorphMenu("bt")
        } else if (clean === "volume" || clean === "audio" || clean === "sound" || clean === "vol" || clean === "mixer") {
            openMorphMenu("vol")
        } else if (clean === "privacy" || clean === "privacidad") {
            openMorphMenu("privacy")
        } else if (clean === "recording" || clean === "grabacion" || clean === "rec") {
            openMorphMenu("recording")
        } else if (clean === "tray" || clean === "systemtray" || clean === "bandeja") {
            openMorphMenu("tray")
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // SEQUENTIAL ANIMATIONS (Kept as-is, just timing and targets)
    // ─────────────────────────────────────────────────────────────────────────

    SequentialAnimation {
        id: openPrivacyMenuAnim

        ScriptAction {
            script: {
                mainContentLayer.enabled = true
                morphingPrivacyCard.visible = true
                privacyDetailView.visible = true
                privacyDetailView.enabled = true
                privacyDetailView.opacity = 0
            }
        }

        ParallelAnimation {
            SpringAnimation { target: morphingPrivacyCard; property: "x"; to: 16; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingPrivacyCard; property: "y"; to: 16; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingPrivacyCard; property: "width"; to: panelRoot.width - 32; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingPrivacyCard; property: "height"; to: panelRoot.privacyGeom.height; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingPrivacyCard; property: "radius"; to: SidePanelConfig.effectiveCornerRadius; spring: 5.5; damping: 0.42; epsilon: 0.25 }

            NumberAnimation { target: morphingPrivacyCard; property: "opacity"; to: 1; duration: 160; easing.type: Easing.OutCubic }

            SequentialAnimation {
                PauseAnimation { duration: 90 }
                NumberAnimation {
                    target: privacyDetailView
                    property: "opacity"
                    to: 1
                    duration: 140
                    easing.type: Easing.OutCubic
                }
            }
        }

        ScriptAction {
            script: {
                morphingPrivacyCard.x = Qt.binding(function() { return 16; });
                morphingPrivacyCard.y = Qt.binding(function() { return 16; });
                morphingPrivacyCard.width = Qt.binding(function() { return panelRoot.width - 32; });
                morphingPrivacyCard.height = Qt.binding(function() { return panelRoot.privacyGeom.height; });
                morphingPrivacyCard.radius = Qt.binding(function() { return SidePanelConfig.effectiveCornerRadius; });
                morphingPrivacyCard.opacity = 1;
            }
        }
    }

    SequentialAnimation {
        id: closePrivacyMenuAnim

        ScriptAction {
            script: {
                privacyDetailView.enabled = false
                topSectionGroup.opacity = 1
            }
        }

        ParallelAnimation {
            SequentialAnimation {
                NumberAnimation {
                    target: privacyDetailView
                    property: "opacity"
                    to: 0
                    duration: 80
                    easing.type: Easing.OutCubic
                }
                ScriptAction {
                    script: {
                        privacyDetailView.visible = false
                    }
                }
            }

            SpringAnimation { target: morphingPrivacyCard; property: "x"; to: panelRoot.topCenterOriginX; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingPrivacyCard; property: "y"; to: 16; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingPrivacyCard; property: "width"; to: 45; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingPrivacyCard; property: "height"; to: 4; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingPrivacyCard; property: "radius"; to: SidePanelConfig.effectiveCornerRadius; spring: 6.0; damping: 0.45; epsilon: 0.08 }

            NumberAnimation { target: morphingPrivacyCard; property: "opacity"; to: 0; duration: 180; easing.type: Easing.OutCubic }
        }

        ScriptAction {
            script: {
                privacyDetailView.visible = false
                privacyDetailView.enabled = false
                morphingPrivacyCard.visible = false
                morphingPrivacyCard.opacity = 0
                mainContentLayer.enabled = true
                panelRoot.privacyMenuOpen = false
                panelRoot.morphingPrivacyCardElevated = false
                morphingPrivacyCard.x = Qt.binding(function() { return panelRoot.topCenterOriginX + mainContentLayer.x; });
                morphingPrivacyCard.y = Qt.binding(function() { return 16; });
                morphingPrivacyCard.width = Qt.binding(function() { return 45; });
                morphingPrivacyCard.height = Qt.binding(function() { return 4; });
                morphingPrivacyCard.radius = Qt.binding(function() { return SidePanelConfig.effectiveCornerRadius; });
            }
        }
    }

    SequentialAnimation {
        id: openTrayMenuAnim

        ScriptAction {
            script: {
                mainContentLayer.enabled = (trayDetailView.currentApp === null)
                morphingTrayCard.visible = true
                trayDetailView.visible = true
                trayDetailView.enabled = true
                trayDetailView.opacity = 0
                if (trayDetailView.resetView) trayDetailView.resetView()
            }
        }

        ParallelAnimation {
            SpringAnimation { target: morphingTrayCard; property: "x"; to: 16; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingTrayCard; property: "y"; to: 16; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingTrayCard; property: "width"; to: panelRoot.width - 32; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingTrayCard; property: "height"; to: (trayDetailView.currentApp !== null ? Math.max(400, panelRoot.height - 32) : panelRoot.topSectionHeight); spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingTrayCard; property: "radius"; to: SidePanelConfig.effectiveCornerRadius; spring: 5.5; damping: 0.42; epsilon: 0.25 }

            NumberAnimation { target: morphingTrayCard; property: "opacity"; to: 1; duration: 160; easing.type: Easing.OutCubic }
            NumberAnimation { target: topSectionGroup; property: "opacity"; to: 0; duration: 140; easing.type: Easing.OutCubic }
            NumberAnimation { target: mainContentLayer; property: "opacity"; to: (trayDetailView.currentApp !== null ? 0 : 1); duration: 140; easing.type: Easing.OutCubic }

            SequentialAnimation {
                PauseAnimation { duration: 90 }
                NumberAnimation {
                    target: trayDetailView
                    property: "opacity"
                    to: 1
                    duration: 140
                    easing.type: Easing.OutCubic
                }
            }
        }

        ScriptAction {
            script: {
                morphingTrayCard.x = Qt.binding(function() { return 16; });
                morphingTrayCard.y = Qt.binding(function() { return 16; });
                morphingTrayCard.width = Qt.binding(function() { return panelRoot.width - 32; });
                morphingTrayCard.height = Qt.binding(function() { return (trayDetailView.currentApp !== null ? Math.max(400, panelRoot.height - 32) : panelRoot.topSectionHeight); });
                morphingTrayCard.radius = Qt.binding(function() { return SidePanelConfig.effectiveCornerRadius; });
                morphingTrayCard.opacity = 1;
            }
        }
    }

    SequentialAnimation {
        id: closeTrayMenuAnim

        ScriptAction {
            script: {
                trayDetailView.enabled = false
            }
        }

        ParallelAnimation {
            SequentialAnimation {
                NumberAnimation {
                    target: trayDetailView
                    property: "opacity"
                    to: 0
                    duration: 80
                    easing.type: Easing.OutCubic
                }
                ScriptAction {
                    script: {
                        trayDetailView.visible = false
                    }
                }
            }

            SpringAnimation { target: morphingTrayCard; property: "x"; to: panelRoot.topCenterOriginX; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingTrayCard; property: "y"; to: 16; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingTrayCard; property: "width"; to: 45; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingTrayCard; property: "height"; to: 4; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingTrayCard; property: "radius"; to: SidePanelConfig.effectiveCornerRadius; spring: 6.0; damping: 0.45; epsilon: 0.08 }

            NumberAnimation { target: morphingTrayCard; property: "opacity"; to: 0; duration: 180; easing.type: Easing.OutCubic }

            SequentialAnimation {
                PauseAnimation { duration: 40 }
                NumberAnimation {
                    target: topSectionGroup
                    property: "opacity"
                    to: 1
                    duration: 180
                    easing.type: Easing.OutCubic
                }
            }

            SequentialAnimation {
                PauseAnimation { duration: 40 }
                NumberAnimation {
                    target: mainContentLayer
                    property: "opacity"
                    to: 1
                    duration: 180
                    easing.type: Easing.OutCubic
                }
            }
        }

        ScriptAction {
            script: {
                trayDetailView.visible = false
                trayDetailView.enabled = false
                morphingTrayCard.visible = false
                morphingTrayCard.opacity = 0
                topSectionGroup.opacity = 1
                mainContentLayer.opacity = 1
                mainContentLayer.enabled = true
                panelRoot.trayMenuOpen = false
                panelRoot.morphingTrayCardElevated = false
                morphingTrayCard.x = Qt.binding(function() { return panelRoot.topCenterOriginX + mainContentLayer.x; });
                morphingTrayCard.y = Qt.binding(function() { return 16; });
                morphingTrayCard.width = Qt.binding(function() { return 45; });
                morphingTrayCard.height = Qt.binding(function() { return 4; });
                morphingTrayCard.radius = Qt.binding(function() { return SidePanelConfig.effectiveCornerRadius; });
            }
        }
    }

    SequentialAnimation {
        id: openRecordingMenuAnim

        ScriptAction {
            script: {
                mainContentLayer.enabled = false
                morphingRecordCard.visible = true
                recordingCardBtnContent.opacity = 1
                recordingDetailView.visible = true
                recordingDetailView.enabled = true
                recordingDetailView.opacity = 0
            }
        }

        ParallelAnimation {
            SpringAnimation { target: morphingRecordCard; property: "x"; to: 16; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingRecordCard; property: "y"; to: 16; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingRecordCard; property: "width"; to: panelRoot.width - 32; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingRecordCard; property: "height"; to: panelRoot.topSectionHeight; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingRecordCard; property: "radius"; to: SidePanelConfig.effectiveCornerRadius; spring: 5.5; damping: 0.42; epsilon: 0.25 }

            NumberAnimation { target: morphingRecordCard; property: "opacity"; to: 1; duration: 140; easing.type: Easing.OutCubic }
            NumberAnimation { target: topSectionGroup; property: "opacity"; to: 0; duration: 140; easing.type: Easing.OutCubic }
            NumberAnimation { target: recordingCardBtnContent; property: "opacity"; to: 0; duration: 120; easing.type: Easing.OutCubic }

            SequentialAnimation {
                PauseAnimation { duration: 90 }
                NumberAnimation {
                    target: recordingDetailView
                    property: "opacity"
                    to: 1
                    duration: 140
                    easing.type: Easing.OutCubic
                }
            }
        }

        ScriptAction {
            script: {
                morphingRecordCard.radius = Qt.binding(function() { return SidePanelConfig.effectiveCornerRadius; });
            }
        }
    }

    SequentialAnimation {
        id: closeRecordingMenuAnim

        ScriptAction {
            script: {
                recordingDetailView.enabled = false
            }
        }

        ParallelAnimation {
            SequentialAnimation {
                NumberAnimation {
                    target: recordingDetailView
                    property: "opacity"
                    to: 0
                    duration: 80
                    easing.type: Easing.OutCubic
                }
                ScriptAction {
                    script: {
                        recordingDetailView.visible = false
                    }
                }
            }

            SpringAnimation { target: morphingRecordCard; property: "x"; to: panelRoot.recordingButtonGeom.x; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingRecordCard; property: "y"; to: panelRoot.recordingButtonGeom.y; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingRecordCard; property: "width"; to: panelRoot.recordingButtonGeom.width; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingRecordCard; property: "height"; to: panelRoot.recordingButtonGeom.height; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingRecordCard; property: "radius"; to: 16; spring: 6.0; damping: 0.45; epsilon: 0.08 }

            SequentialAnimation {
                PauseAnimation { duration: 40 }
                NumberAnimation {
                    target: topSectionGroup
                    property: "opacity"
                    to: 1
                    duration: 180
                    easing.type: Easing.OutCubic
                }
            }

            SequentialAnimation {
                PauseAnimation { duration: 60 }
                NumberAnimation { target: recordingCardBtnContent; property: "opacity"; to: 1; duration: 140; easing.type: Easing.OutCubic }
            }
        }

        ScriptAction {
            script: {
                recordingDetailView.visible = false
                recordingDetailView.enabled = false
                morphingRecordCard.visible = false
                recordingCardBtnContent.opacity = 1
                topSectionGroup.opacity = 1
                mainContentLayer.enabled = true
                panelRoot.recordingMenuOpen = false
                panelRoot.morphingRecordCardElevated = false
                morphingRecordCard.radius = 16
            }
        }
    }

    SequentialAnimation {
        id: openVolMenuAnim

        ScriptAction {
            script: {
                mainContentLayer.enabled = false
                morphingVolCard.visible = true
                volDetailView.visible = true
                volDetailView.enabled = true
                volDetailView.opacity = 0
            }
        }

        ParallelAnimation {
            SpringAnimation { target: morphingVolCard; property: "x"; to: 16; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingVolCard; property: "y"; to: 16; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingVolCard; property: "width"; to: Math.max(300, panelRoot.width - 32); spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingVolCard; property: "height"; to: Math.max(400, panelRoot.height - 32); spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingVolCard; property: "radius"; to: SidePanelConfig.effectiveCornerRadius; spring: 5.5; damping: 0.42; epsilon: 0.25 }

            NumberAnimation { target: mainContentLayer; property: "opacity"; to: 0; duration: 140; easing.type: Easing.OutCubic }
            NumberAnimation { target: volCardBtnContent; property: "opacity"; to: 0; duration: 120; easing.type: Easing.OutCubic }

            SequentialAnimation {
                PauseAnimation { duration: 90 }
                NumberAnimation {
                    target: volDetailView
                    property: "opacity"
                    to: 1
                    duration: 140
                    easing.type: Easing.OutCubic
                }
            }
        }

        ScriptAction {
            script: {
                morphingVolCard.x = Qt.binding(function() { return 16; });
                morphingVolCard.y = Qt.binding(function() { return 16; });
                morphingVolCard.width = Qt.binding(function() { return Math.max(300, panelRoot.width - 32); });
                morphingVolCard.height = Qt.binding(function() { return Math.max(400, panelRoot.height - 32); });
                morphingVolCard.radius = Qt.binding(function() { return SidePanelConfig.effectiveCornerRadius; });
            }
        }
    }

    SequentialAnimation {
        id: closeVolMenuAnim

        ScriptAction {
            script: {
                volDetailView.enabled = false
                mainContentLayer.enabled = true
            }
        }

        ParallelAnimation {
            SequentialAnimation {
                NumberAnimation {
                    target: volDetailView
                    property: "opacity"
                    to: 0
                    duration: 80
                    easing.type: Easing.OutCubic
                }
                ScriptAction {
                    script: {
                        volDetailView.visible = false
                    }
                }
            }

            SpringAnimation { target: morphingVolCard; property: "x"; to: panelRoot.volButtonGeom.x; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingVolCard; property: "y"; to: panelRoot.volButtonGeom.y; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingVolCard; property: "width"; to: panelRoot.volButtonGeom.width; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingVolCard; property: "height"; to: panelRoot.volButtonGeom.height; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingVolCard; property: "radius"; to: 14; spring: 6.0; damping: 0.45; epsilon: 0.08 }

            SequentialAnimation {
                PauseAnimation { duration: 40 }
                NumberAnimation {
                    target: mainContentLayer
                    property: "opacity"
                    to: 1
                    duration: 180
                    easing.type: Easing.OutCubic
                }
            }

            SequentialAnimation {
                PauseAnimation { duration: 60 }
                NumberAnimation { target: volCardBtnContent; property: "opacity"; to: 1; duration: 140; easing.type: Easing.OutCubic }
            }
        }

        ScriptAction {
            script: {
                volDetailView.visible = false
                volDetailView.enabled = false
                morphingVolCard.visible = true
                volCardBtnContent.opacity = 1
                mainContentLayer.opacity = 1
                mainContentLayer.enabled = true
                panelRoot.volMenuOpen = false
                panelRoot.morphingVolCardElevated = false
                morphingVolCard.x = Qt.binding(function() { return panelRoot.volButtonGeom.x + mainContentLayer.x; });
                morphingVolCard.y = Qt.binding(function() { return panelRoot.volButtonGeom.y; });
                morphingVolCard.width = Qt.binding(function() { return panelRoot.volButtonGeom.width; });
                morphingVolCard.height = Qt.binding(function() { return panelRoot.volButtonGeom.height; });
                morphingVolCard.radius = 14;
            }
        }
    }

    SequentialAnimation {
        id: openBtMenuAnim

        ScriptAction {
            script: {
                mainContentLayer.enabled = false
                morphingBtCard.visible = true
                btDetailView.visible = true
                btDetailView.enabled = true
                btDetailView.opacity = 0
            }
        }

        ParallelAnimation {
            SpringAnimation { target: morphingBtCard; property: "x"; to: 16; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingBtCard; property: "y"; to: 16; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingBtCard; property: "width"; to: Math.max(300, panelRoot.width - 32); spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingBtCard; property: "height"; to: Math.max(400, panelRoot.height - 32); spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingBtCard; property: "radius"; to: SidePanelConfig.effectiveCornerRadius; spring: 5.5; damping: 0.42; epsilon: 0.25 }

            NumberAnimation { target: mainContentLayer; property: "opacity"; to: 0; duration: 140; easing.type: Easing.OutCubic }
            NumberAnimation { target: btCardBtnContent; property: "opacity"; to: 0; duration: 120; easing.type: Easing.OutCubic }

            SequentialAnimation {
                PauseAnimation { duration: 90 }
                NumberAnimation {
                    target: btDetailView
                    property: "opacity"
                    to: 1
                    duration: 140
                    easing.type: Easing.OutCubic
                }
            }
        }

        ScriptAction {
            script: {
                morphingBtCard.x = Qt.binding(function() { return 16; });
                morphingBtCard.y = Qt.binding(function() { return 16; });
                morphingBtCard.width = Qt.binding(function() { return Math.max(300, panelRoot.width - 32); });
                morphingBtCard.height = Qt.binding(function() { return Math.max(400, panelRoot.height - 32); });
                morphingBtCard.radius = Qt.binding(function() { return SidePanelConfig.effectiveCornerRadius; });
            }
        }
    }

    SequentialAnimation {
        id: closeBtMenuAnim

        ScriptAction {
            script: {
                btDetailView.enabled = false
                mainContentLayer.enabled = true
            }
        }

        ParallelAnimation {
            SequentialAnimation {
                NumberAnimation {
                    target: btDetailView
                    property: "opacity"
                    to: 0
                    duration: 80
                    easing.type: Easing.OutCubic
                }
                ScriptAction {
                    script: {
                        btDetailView.visible = false
                    }
                }
            }

            SpringAnimation { target: morphingBtCard; property: "x"; to: panelRoot.btButtonGeom.x; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingBtCard; property: "y"; to: panelRoot.btButtonGeom.y; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingBtCard; property: "width"; to: panelRoot.btButtonGeom.width; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingBtCard; property: "height"; to: panelRoot.btButtonGeom.height; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingBtCard; property: "radius"; to: 16; spring: 6.0; damping: 0.45; epsilon: 0.08 }

            SequentialAnimation {
                PauseAnimation { duration: 40 }
                NumberAnimation {
                    target: mainContentLayer
                    property: "opacity"
                    to: 1
                    duration: 180
                    easing.type: Easing.OutCubic
                }
            }

            SequentialAnimation {
                PauseAnimation { duration: 60 }
                NumberAnimation { target: btCardBtnContent; property: "opacity"; to: 1; duration: 140; easing.type: Easing.OutCubic }
            }
        }

        ScriptAction {
            script: {
                btDetailView.visible = false
                btDetailView.enabled = false
                morphingBtCard.visible = true
                btCardBtnContent.opacity = 1
                mainContentLayer.opacity = 1
                mainContentLayer.enabled = true
                panelRoot.btMenuOpen = false
                panelRoot.morphingBtCardElevated = false
                morphingBtCard.x = Qt.binding(function() { return panelRoot.btButtonGeom.x + mainContentLayer.x; });
                morphingBtCard.y = Qt.binding(function() { return panelRoot.btButtonGeom.y; });
                morphingBtCard.width = Qt.binding(function() { return panelRoot.btButtonGeom.width; });
                morphingBtCard.height = Qt.binding(function() { return panelRoot.btButtonGeom.height; });
                morphingBtCard.radius = 16;
            }
        }
    }

    SequentialAnimation {
        id: openWifiMenuAnim

        ScriptAction {
            script: {
                mainContentLayer.enabled = false
                morphingWifiCard.visible = true
                wifiDetailView.visible = true
                wifiDetailView.enabled = true
                wifiDetailView.opacity = 0
            }
        }

        ParallelAnimation {
            SpringAnimation { target: morphingWifiCard; property: "x"; to: 16; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingWifiCard; property: "y"; to: 16; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingWifiCard; property: "width"; to: Math.max(300, panelRoot.width - 32); spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingWifiCard; property: "height"; to: Math.max(400, panelRoot.height - 32); spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingWifiCard; property: "radius"; to: SidePanelConfig.effectiveCornerRadius; spring: 5.5; damping: 0.42; epsilon: 0.25 }

            NumberAnimation { target: mainContentLayer; property: "opacity"; to: 0; duration: 140; easing.type: Easing.OutCubic }
            NumberAnimation { target: wifiCardBtnContent; property: "opacity"; to: 0; duration: 120; easing.type: Easing.OutCubic }

            SequentialAnimation {
                PauseAnimation { duration: 90 }
                NumberAnimation {
                    target: wifiDetailView
                    property: "opacity"
                    to: 1
                    duration: 140
                    easing.type: Easing.OutCubic
                }
            }
        }

        ScriptAction {
            script: {
                morphingWifiCard.x = Qt.binding(function() { return 16; });
                morphingWifiCard.y = Qt.binding(function() { return 16; });
                morphingWifiCard.width = Qt.binding(function() { return Math.max(300, panelRoot.width - 32); });
                morphingWifiCard.height = Qt.binding(function() { return Math.max(400, panelRoot.height - 32); });
                morphingWifiCard.radius = Qt.binding(function() { return SidePanelConfig.effectiveCornerRadius; });
            }
        }
    }

    SequentialAnimation {
        id: closeWifiMenuAnim

        ScriptAction {
            script: {
                wifiDetailView.enabled = false
                mainContentLayer.enabled = true
            }
        }

        ParallelAnimation {
            SequentialAnimation {
                NumberAnimation {
                    target: wifiDetailView
                    property: "opacity"
                    to: 0
                    duration: 80
                    easing.type: Easing.OutCubic
                }
                ScriptAction {
                    script: {
                        wifiDetailView.visible = false
                    }
                }
            }

            SpringAnimation { target: morphingWifiCard; property: "x"; to: panelRoot.wifiButtonGeom.x; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingWifiCard; property: "y"; to: panelRoot.wifiButtonGeom.y; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingWifiCard; property: "width"; to: panelRoot.wifiButtonGeom.width; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingWifiCard; property: "height"; to: panelRoot.wifiButtonGeom.height; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingWifiCard; property: "radius"; to: 16; spring: 6.0; damping: 0.45; epsilon: 0.08 }

            SequentialAnimation {
                PauseAnimation { duration: 40 }
                NumberAnimation {
                    target: mainContentLayer
                    property: "opacity"
                    to: 1
                    duration: 180
                    easing.type: Easing.OutCubic
                }
            }

            SequentialAnimation {
                PauseAnimation { duration: 60 }
                NumberAnimation { target: wifiCardBtnContent; property: "opacity"; to: 1; duration: 140; easing.type: Easing.OutCubic }
            }
        }

        ScriptAction {
            script: {
                wifiDetailView.visible = false
                wifiDetailView.enabled = false
                morphingWifiCard.visible = true
                wifiCardBtnContent.opacity = 1
                mainContentLayer.opacity = 1
                mainContentLayer.enabled = true
                panelRoot.wifiMenuOpen = false
                panelRoot.morphingCardElevated = false
                morphingWifiCard.x = Qt.binding(function() { return panelRoot.wifiButtonGeom.x + mainContentLayer.x; });
                morphingWifiCard.y = Qt.binding(function() { return panelRoot.wifiButtonGeom.y; });
                morphingWifiCard.width = Qt.binding(function() { return panelRoot.wifiButtonGeom.width; });
                morphingWifiCard.height = Qt.binding(function() { return panelRoot.wifiButtonGeom.height; });
                morphingWifiCard.radius = 16;
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // CAPA PRINCIPAL DE ELEMENTOS
    // ─────────────────────────────────────────────────────────────────────────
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

                // ── 1. SECCIÓN DE BATERÍA (Condicional y Suelta) ─────────────────
                BatterySection {}

                // ── 2. SECCIÓN AJUSTES RÁPIDOS ──────────────────────────────────
                QuickSettingsGrid {
                    id: qs
                    panelRoot: hostPanel
                }
            }

            // Placeholder para calcular geometría dinámica del submenú de Privacidad
            Item {
                id: privacySpacePlaceholder
                Layout.fillWidth: true
                visible: panelRoot.privacyMenuOpen
                implicitHeight: visible ? panelRoot.privacyGeom.height : 0
            }

            // ── 3. SECCIÓN NOTIFICACIONES ─────────────────────────────────────
            NotificationSection {
                panelRoot: hostPanel
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MORPHING CONTAINERS
    // ─────────────────────────────────────────────────────────────────────────
    Rectangle {
        id: morphingWifiCard
        z: panelRoot.morphingCardElevated ? 15 : 5
        x: (openWifiMenuAnim.running || closeWifiMenuAnim.running) ? morphingWifiCard.x : (panelRoot.wifiMenuOpen ? 16 : (panelRoot.wifiButtonGeom.x + mainContentLayer.x))
        y: (openWifiMenuAnim.running || closeWifiMenuAnim.running) ? morphingWifiCard.y : (panelRoot.wifiMenuOpen ? 16 : panelRoot.wifiButtonGeom.y)
        width: (openWifiMenuAnim.running || closeWifiMenuAnim.running) ? morphingWifiCard.width : (panelRoot.wifiMenuOpen ? Math.max(300, panelRoot.width - 32) : panelRoot.wifiButtonGeom.width)
        height: (openWifiMenuAnim.running || closeWifiMenuAnim.running) ? morphingWifiCard.height : (panelRoot.wifiMenuOpen ? Math.max(400, panelRoot.height - 32) : panelRoot.wifiButtonGeom.height)
        radius: (openWifiMenuAnim.running || closeWifiMenuAnim.running) ? morphingWifiCard.radius : (panelRoot.wifiMenuOpen ? SidePanelConfig.effectiveCornerRadius : 16)
        color: panelRoot.activeWifiColor
        Behavior on color {
            enabled: Theme.animationsEnabled
            ColorAnimation { duration: 250; easing.type: Easing.OutCubic }
        }
        property color contentTextColor: WifiState.wifiEnabled ? Theme.textOn(panelRoot.activeWifiColor) : panelRoot.wifiOffTextColor
        Behavior on contentTextColor {
            enabled: Theme.animationsEnabled
            ColorAnimation { duration: 200 }
        }
        clip: true
        opacity: panelRoot.morphingCardElevated ? 1 : 0
        Behavior on opacity {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
        }
        visible: panelRoot.morphingCardElevated || openWifiMenuAnim.running || closeWifiMenuAnim.running

        RowLayout {
            id: wifiCardBtnContent
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 52
            anchors.leftMargin: 12
            anchors.rightMargin: 8
            spacing: 8
            z: 10
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                RowLayout {
                    anchors.fill: parent
                    spacing: 8
                    Image {
                        width: 18; height: 18
                        source: {
                            if (WifiState.ethernetConnected) return Theme.iconsPath + "ethernet.svg"
                            if (!WifiState.wifiEnabled || !WifiState.isConnected) return Theme.iconsPath + "wifi-off.svg"
                            if (WifiState.signalLevel === 1) return Theme.iconsPath + "wifi-1.svg"
                            if (WifiState.signalLevel === 2) return Theme.iconsPath + "wifi-2.svg"
                            return Theme.iconsPath + "wifi-3.svg"
                        }
                        sourceSize: Qt.size(18, 18)
                        layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: morphingWifiCard.contentTextColor }
                    }
                    Text {
                        text: WifiState.wifiEnabled ? (WifiState.currentSsid !== "" ? WifiState.currentSsid : "WI-FI") : "WI-FI"
                        color: morphingWifiCard.contentTextColor
                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSubheading; bold: true }
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }
            Item {
                width: 28; height: 28
                Layout.alignment: Qt.AlignVCenter
                Image {
                    anchors.centerIn: parent
                    width: 16; height: 16
                    source: Theme.iconsPath + "chevron-right.svg"
                    sourceSize: Qt.size(16, 16)
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: morphingWifiCard.contentTextColor }
                }
            }
        }

        Item {
            id: wifiDetailView
            z: 20
            anchors.fill: parent
            anchors.margins: 16
            opacity: 0
            visible: false

            Loader {
                anchors.fill: parent
                active: panelRoot.wifiMenuOpen || openWifiMenuAnim.running || closeWifiMenuAnim.running
                sourceComponent: Component {
                    WifiSubmenu {
                        panelRoot: hostPanel
                        morphingCard: morphingWifiCard
                    }
                }
            }
        }
    }

    Rectangle {
        id: morphingBtCard
        z: panelRoot.morphingBtCardElevated ? 15 : 5
        x: (openBtMenuAnim.running || closeBtMenuAnim.running) ? morphingBtCard.x : (panelRoot.btMenuOpen ? 16 : (panelRoot.btButtonGeom.x + mainContentLayer.x))
        y: (openBtMenuAnim.running || closeBtMenuAnim.running) ? morphingBtCard.y : (panelRoot.btMenuOpen ? 16 : panelRoot.btButtonGeom.y)
        width: (openBtMenuAnim.running || closeBtMenuAnim.running) ? morphingBtCard.width : (panelRoot.btMenuOpen ? Math.max(300, panelRoot.width - 32) : panelRoot.btButtonGeom.width)
        height: (openBtMenuAnim.running || closeBtMenuAnim.running) ? morphingBtCard.height : (panelRoot.btMenuOpen ? Math.max(400, panelRoot.height - 32) : panelRoot.btButtonGeom.height)
        radius: (openBtMenuAnim.running || closeBtMenuAnim.running) ? morphingBtCard.radius : (panelRoot.btMenuOpen ? SidePanelConfig.effectiveCornerRadius : 16)
        color: panelRoot.activeBtColor
        Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
        property color contentTextColor: panelRoot.btEnabled ? Theme.textOn(panelRoot.activeBtColor) : panelRoot.wifiOffTextColor
        Behavior on contentTextColor { enabled: Theme.animationsEnabled; ColorAnimation { duration: 200 } }
        clip: true
        opacity: panelRoot.morphingBtCardElevated ? 1 : 0
        Behavior on opacity { enabled: Theme.animationsEnabled; NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
        visible: panelRoot.morphingBtCardElevated || openBtMenuAnim.running || closeBtMenuAnim.running

        RowLayout {
            id: btCardBtnContent
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 52
            anchors.leftMargin: 12
            anchors.rightMargin: 8
            spacing: 8
            z: 10
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                RowLayout {
                    anchors.fill: parent
                    spacing: 8
                    Image {
                        width: 18; height: 18
                        source: Theme.iconsPath + (panelRoot.btEnabled ? "bluetooth-connected.svg" : "bluetooth-off.svg")
                        sourceSize: Qt.size(18, 18)
                        layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: morphingBtCard.contentTextColor }
                    }
                    Text {
                        text: I18n.t("applets.bluetooth.title", "Bluetooth")
                        color: morphingBtCard.contentTextColor
                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSubheading; bold: true }
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }
            Item {
                width: 28; height: 28
                Layout.alignment: Qt.AlignVCenter
                Image {
                    anchors.centerIn: parent
                    width: 16; height: 16
                    source: Theme.iconsPath + "chevron-right.svg"
                    sourceSize: Qt.size(16, 16)
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: morphingBtCard.contentTextColor }
                }
            }
        }

        Item {
            id: btDetailView
            z: 20
            anchors.fill: parent
            anchors.margins: 16
            opacity: 0
            visible: false

            Loader {
                anchors.fill: parent
                active: panelRoot.btMenuOpen || openBtMenuAnim.running || closeBtMenuAnim.running
                sourceComponent: Component {
                    BluetoothSubmenu {
                        panelRoot: hostPanel
                        morphingCard: morphingBtCard
                    }
                }
            }
        }
    }

    Rectangle {
        id: morphingVolCard
        z: panelRoot.morphingVolCardElevated ? 15 : 5
        x: (openVolMenuAnim.running || closeVolMenuAnim.running) ? morphingVolCard.x : (panelRoot.volMenuOpen ? 16 : (panelRoot.volButtonGeom.x + mainContentLayer.x))
        y: (openVolMenuAnim.running || closeVolMenuAnim.running) ? morphingVolCard.y : (panelRoot.volMenuOpen ? 16 : panelRoot.volButtonGeom.y)
        width: (openVolMenuAnim.running || closeVolMenuAnim.running) ? morphingVolCard.width : (panelRoot.volMenuOpen ? Math.max(300, panelRoot.width - 32) : panelRoot.volButtonGeom.width)
        height: (openVolMenuAnim.running || closeVolMenuAnim.running) ? morphingVolCard.height : (panelRoot.volMenuOpen ? Math.max(400, panelRoot.height - 32) : panelRoot.volButtonGeom.height)
        radius: (openVolMenuAnim.running || closeVolMenuAnim.running) ? morphingVolCard.radius : (panelRoot.volMenuOpen ? SidePanelConfig.effectiveCornerRadius : 14)
        color: panelRoot.volMenuOpen ? panelRoot.activeVolColor : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
        Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
        property color contentTextColor: panelRoot.wifiOffTextColor
        Behavior on contentTextColor { enabled: Theme.animationsEnabled; ColorAnimation { duration: 200 } }
        clip: true
        opacity: (panelRoot.morphingVolCardElevated || openVolMenuAnim.running || closeVolMenuAnim.running) ? 1 : 0
        visible: opacity > 0

        Item {
            id: volCardBtnContent
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 38
            z: 10
            Image {
                anchors.centerIn: parent
                width: 16; height: 16
                source: Theme.iconsPath + "chevron-right.svg"
                sourceSize: Qt.size(16, 16)
                layer.enabled: true
                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.readableOn(Theme.accent, panelRoot.wifiOffColor, 4.0) }
            }
        }

        Item {
            id: volDetailView
            z: 20
            anchors.fill: parent
            anchors.margins: 16
            opacity: 0
            visible: false

            Loader {
                anchors.fill: parent
                active: panelRoot.volMenuOpen || openVolMenuAnim.running || closeVolMenuAnim.running
                sourceComponent: Component {
                    AudioSubmenu {
                        panelRoot: hostPanel
                        morphingCard: morphingVolCard
                    }
                }
            }
        }
    }

    Rectangle {
        id: morphingPrivacyCard
        z: panelRoot.morphingPrivacyCardElevated ? 15 : 5
        x: (openPrivacyMenuAnim.running || closePrivacyMenuAnim.running) ? morphingPrivacyCard.x : (panelRoot.privacyMenuOpen ? 16 : (panelRoot.topCenterOriginX + mainContentLayer.x))
        y: (openPrivacyMenuAnim.running || closePrivacyMenuAnim.running) ? morphingPrivacyCard.y : (panelRoot.privacyMenuOpen ? 16 : 16)
        width: (openPrivacyMenuAnim.running || closePrivacyMenuAnim.running) ? morphingPrivacyCard.width : (panelRoot.privacyMenuOpen ? (panelRoot.width - 32) : 45)
        height: (openPrivacyMenuAnim.running || closePrivacyMenuAnim.running) ? morphingPrivacyCard.height : (panelRoot.privacyMenuOpen ? panelRoot.privacyGeom.height : 4)
        radius: (openPrivacyMenuAnim.running || closePrivacyMenuAnim.running) ? morphingPrivacyCard.radius : SidePanelConfig.effectiveCornerRadius
        Behavior on height { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && panelRoot.privacyMenuOpen && !openPrivacyMenuAnim.running && !closePrivacyMenuAnim.running; SpringAnimation { spring: 3.8; damping: 0.35; epsilon: 0.25 } }
        color: PrivacyState.sshActive ? "#FF8C00" : "#3DDC84"
        Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
        clip: true
        opacity: panelRoot.morphingPrivacyCardElevated ? 1 : 0
        visible: panelRoot.morphingPrivacyCardElevated || openPrivacyMenuAnim.running || closePrivacyMenuAnim.running

        MouseArea { anchors.fill: parent; onClicked: (mouse) => { mouse.accepted = true } }

        Item {
            id: privacyDetailView
            z: 20
            anchors.fill: parent
            opacity: 0
            visible: false
            implicitHeight: privacyLoader.item ? privacyLoader.item.implicitHeight : 0
            onImplicitHeightChanged: if (panelRoot.privacyMenuOpen) panelRoot.updatePrivacyGeom()

            Loader {
                id: privacyLoader
                anchors.fill: parent
                active: panelRoot.privacyMenuOpen || openPrivacyMenuAnim.running || closePrivacyMenuAnim.running
                sourceComponent: Component {
                    PrivacySubmenu {
                        panelRoot: hostPanel
                        morphingCard: morphingPrivacyCard
                    }
                }
            }
        }
    }

    Rectangle {
        id: morphingTrayCard
        z: panelRoot.morphingTrayCardElevated ? 15 : 5
        x: (openTrayMenuAnim.running || closeTrayMenuAnim.running) ? morphingTrayCard.x : (panelRoot.trayMenuOpen ? 16 : (panelRoot.topCenterOriginX + mainContentLayer.x))
        y: (openTrayMenuAnim.running || closeTrayMenuAnim.running) ? morphingTrayCard.y : (panelRoot.trayMenuOpen ? 16 : 16)
        width: (openTrayMenuAnim.running || closeTrayMenuAnim.running) ? morphingTrayCard.width : (panelRoot.trayMenuOpen ? (panelRoot.width - 32) : 45)
        height: (openTrayMenuAnim.running || closeTrayMenuAnim.running)
            ? morphingTrayCard.height
            : (panelRoot.trayMenuOpen
                ? (trayDetailView.currentApp !== null ? Math.max(400, panelRoot.height - 32) : panelRoot.topSectionHeight)
                : 4)
        radius: (openTrayMenuAnim.running || closeTrayMenuAnim.running) ? morphingTrayCard.radius : SidePanelConfig.effectiveCornerRadius
        Behavior on height { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && panelRoot.trayMenuOpen && !openTrayMenuAnim.running && !closeTrayMenuAnim.running; SpringAnimation { spring: 3.8; damping: 0.35; epsilon: 0.25 } }
        color: panelRoot.wifiOffColor
        Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
        clip: true
        opacity: panelRoot.morphingTrayCardElevated ? 1 : 0
        visible: (panelRoot.morphingTrayCardElevated || openTrayMenuAnim.running || closeTrayMenuAnim.running) && panelRoot.activePage === 0

        MouseArea { anchors.fill: parent; onClicked: (mouse) => { mouse.accepted = true } }

        Connections {
            target: trayDetailView
            function onCurrentAppChanged() {
                if (panelRoot.trayMenuOpen && !openTrayMenuAnim.running && !closeTrayMenuAnim.running) {
                    mainContentLayer.opacity = trayDetailView.currentApp !== null ? 0 : 1
                }
            }
        }

        SystemTraySubmenu {
            id: trayDetailView
            z: 20
            anchors.fill: parent
            opacity: 0
            visible: false
            panelRoot: hostPanel
            morphingCard: morphingTrayCard
        }
    }

    Rectangle {
        id: morphingRecordCard
        z: panelRoot.morphingRecordCardElevated ? 15 : 5
        x: (openRecordingMenuAnim.running || closeRecordingMenuAnim.running) ? morphingRecordCard.x : (panelRoot.recordingMenuOpen ? 16 : (panelRoot.recordingButtonGeom.x + mainContentLayer.x))
        y: (openRecordingMenuAnim.running || closeRecordingMenuAnim.running) ? morphingRecordCard.y : (panelRoot.recordingMenuOpen ? 16 : (panelRoot.recordingButtonGeom.y + mainContentLayer.y))
        width: (openRecordingMenuAnim.running || closeRecordingMenuAnim.running) ? morphingRecordCard.width : (panelRoot.recordingMenuOpen ? (panelRoot.width - 32) : panelRoot.recordingButtonGeom.width)
        height: (openRecordingMenuAnim.running || closeRecordingMenuAnim.running) ? morphingRecordCard.height : (panelRoot.recordingMenuOpen ? panelRoot.topSectionHeight : panelRoot.recordingButtonGeom.height)
        radius: (openRecordingMenuAnim.running || closeRecordingMenuAnim.running) ? morphingRecordCard.radius : (panelRoot.recordingMenuOpen ? SidePanelConfig.effectiveCornerRadius : 16)
        Behavior on height { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && panelRoot.recordingMenuOpen && !openRecordingMenuAnim.running && !closeRecordingMenuAnim.running; SpringAnimation { spring: 3.8; damping: 0.35; epsilon: 0.25 } }
        color: RecordingState.recording ? Qt.rgba(0.92, 0.15, 0.15, 1.0) : panelRoot.wifiOffColor
        Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
        clip: true
        opacity: panelRoot.morphingRecordCardElevated ? 1 : 0
        Behavior on opacity { enabled: Theme.animationsEnabled; NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
        visible: (panelRoot.morphingRecordCardElevated || openRecordingMenuAnim.running || closeRecordingMenuAnim.running) && panelRoot.activePage === 0

        MouseArea { anchors.fill: parent; onClicked: (mouse) => { mouse.accepted = true } }

        RowLayout {
            id: recordingCardBtnContent
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 52
            anchors.leftMargin: 12
            anchors.rightMargin: 8
            spacing: 8
            z: 10
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                RowLayout {
                    anchors.fill: parent
                    spacing: 8
                    Image {
                        width: 18; height: 18
                        source: Theme.iconsPath + "screen-record.svg"
                        sourceSize: Qt.size(18, 18)
                        layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: panelRoot.recordingActive ? "#ffffff" : panelRoot.wifiOffTextColor }
                    }
                    Text {
                        text: I18n.t("applets.quicksettings.recording", "Grabación")
                        color: panelRoot.recordingActive ? "#ffffff" : panelRoot.wifiOffTextColor
                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSubheading; bold: true }
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }
            Item {
                width: 28; height: 28
                Layout.alignment: Qt.AlignVCenter
                Image {
                    anchors.centerIn: parent
                    width: 14; height: 14
                    source: Theme.iconsPath + "chevron-right.svg"
                    sourceSize: Qt.size(14, 14)
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: panelRoot.recordingActive ? "#ffffff" : Qt.rgba(panelRoot.wifiOffTextColor.r, panelRoot.wifiOffTextColor.g, panelRoot.wifiOffTextColor.b, 0.65) }
                }
            }
        }

        Item {
            id: recordingDetailView
            z: 20
            anchors.fill: parent
            opacity: 0
            visible: false

            Loader {
                anchors.fill: parent
                active: panelRoot.recordingMenuOpen || openRecordingMenuAnim.running || closeRecordingMenuAnim.running
                sourceComponent: Component {
                    RecordingSubmenu {
                        panelRoot: hostPanel
                        morphingCard: morphingRecordCard
                    }
                }
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // CAPA PÁGINA 2: RELOJ Y CALENDARIO
    // ─────────────────────────────────────────────────────────────────────────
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

    // ─────────────────────────────────────────────────────────────────────────
    // SUBMENÚ SECRETO: BUSCADOR DE WALLPAPERS (abierto solo por atajo / IPC)
    // ─────────────────────────────────────────────────────────────────────────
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

    // ─────────────────────────────────────────────────────────────────────────
    // INDICADOR DE PÁGINAS (PUNTOS ABAJO) & CONTROL SCROLL HORIZONTAL
    // ─────────────────────────────────────────────────────────────────────────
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
