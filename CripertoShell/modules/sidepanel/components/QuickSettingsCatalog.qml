import QtQuick
import Quickshell
import Quickshell.Bluetooth
import CripertoShell 1.0

// QuickSettingsCatalog.qml — Catálogo centralizado de botones built-in y personalizados.
// Puede instanciarse con panelRoot (en SidePanel) o sin él (en ConfigApp para listar/previsualizar).
QtObject {
    id: catalog

    property Item panelRoot: null

    readonly property bool wifiHardwareAvailable: WifiState.wifiAvailable
    readonly property bool btHardwareAvailable: BluetoothState.available || (Bluetooth.defaultAdapter !== null)

    function isTileSupported(tileId) {
        if (!tileId) return false;
        var id = String(tileId);
        if (id === "wifi") return wifiHardwareAvailable;
        if (id === "bluetooth") return btHardwareAvailable;
        return true;
    }

    readonly property color offColor: (panelRoot && panelRoot.wifiOffColor !== undefined)
        ? panelRoot.wifiOffColor
        : Theme.elevatedSurface(Theme.surface, 0.14, -0.10, 1.0)
    readonly property color offTextColor: (panelRoot && panelRoot.wifiOffTextColor !== undefined)
        ? panelRoot.wifiOffTextColor
        : Theme.textOn(offColor)
    readonly property color onColor: Theme.accent
    readonly property color onTextColor: Theme.textOn(Theme.accent)

    function resolveCustomIcon(iconStr) {
        var raw = (iconStr || "").toString().trim();
        if (raw === "") return Theme.iconsPath + "terminal.svg";
        if (raw.indexOf("file://") === 0 || raw.indexOf("qrc://") === 0) return raw;
        if (raw.charAt(0) === "/" || raw.indexOf("~/") === 0 || raw.charAt(0) === "$") {
            return "file://" + ConfigIO.resolvePath(raw);
        }
        return Theme.iconsPath + raw;
    }

    function allBuiltinMetadata() {
        return [
            { id: "wifi",         title: I18n.t("applets.wifi.title", "Wi-Fi"),                            iconSource: Theme.iconsPath + "wifi-3.svg",               hasSubmenu: true,  isCustom: false },
            { id: "bluetooth",    title: I18n.t("applets.bluetooth.title", "Bluetooth"),                   iconSource: Theme.iconsPath + "bluetooth-connected.svg",  hasSubmenu: true,  isCustom: false },
            { id: "nightlight",   title: I18n.t("applets.quicksettings.nightlight", "Luz nocturna"),       iconSource: Theme.iconsPath + "weather/nightlight.svg",   hasSubmenu: false, isCustom: false },
            { id: "recording",    title: I18n.t("applets.quicksettings.recording", "Grabación"),           iconSource: Theme.iconsPath + "screen-record.svg",        hasSubmenu: true,  isCustom: false },
            { id: "tray",         title: I18n.t("applets.quicksettings.tray", "Bandeja"),                  iconSource: Theme.iconsPath + "tab.svg",                  hasSubmenu: true,  isCustom: false },
            { id: "dnd",          title: I18n.t("applets.quicksettings.dnd", "No molestar"),               iconSource: Theme.iconsPath + "notifications-off.svg",    hasSubmenu: false, isCustom: false },
            { id: "gamemode",     title: I18n.t("applets.quicksettings.gamemode", "Modo Juego"),           iconSource: Theme.iconsPath + "joystick.svg",             hasSubmenu: false, isCustom: false },
            { id: "caffeine",     title: I18n.t("applets.quicksettings.caffeine", "Cafeína"),              iconSource: Theme.iconsPath + "coffee.svg",               hasSubmenu: false, isCustom: false },
            { id: "powerprofile", title: I18n.t("applets.quicksettings.power_profile", "Energía"),         iconSource: Theme.iconsPath + "balance.svg",              hasSubmenu: true,  isCustom: false },
            { id: "wallpapers",   title: I18n.t("applets.quicksettings.wallpapers", "Fondos"),             iconSource: Theme.iconsPath + "wallpaper.svg",            hasSubmenu: false, isCustom: false },
            { id: "calendar",     title: I18n.t("applets.quicksettings.calendar", "Calendario"),           iconSource: Theme.iconsPath + "calendar.svg",             hasSubmenu: false, isCustom: false },
            { id: "settings",     title: I18n.t("applets.quicksettings.settings", "Ajustes"),              iconSource: Theme.iconsPath + "settings.svg",             hasSubmenu: false, isCustom: false },
            { id: "lock",         title: I18n.t("applets.quicksettings.lock", "Bloquear"),                 iconSource: Theme.iconsPath + "lock.svg",                 hasSubmenu: false, isCustom: false },
            { id: "powermenu",    title: I18n.t("applets.quicksettings.powermenu", "Apagar"),              iconSource: Theme.iconsPath + "shutdown.svg",             hasSubmenu: false, isCustom: false }
        ];
    }

    function allAvailableTiles() {
        var rawBuiltin = allBuiltinMetadata();
        var list = [];
        for (var k = 0; k < rawBuiltin.length; k++) {
            if (rawBuiltin[k] && isTileSupported(rawBuiltin[k].id)) {
                list.push(rawBuiltin[k]);
            }
        }
        var customBtns = SidePanelConfig.customQuickButtons || [];
        for (var i = 0; i < customBtns.length; i++) {
            var b = customBtns[i];
            if (!b || !b.id) continue;
            list.push({
                id: b.id,
                title: b.label,
                iconSource: resolveCustomIcon(b.icon),
                colorizeIcon: b.colorizeIcon !== false,
                hasSubmenu: false,
                isCustom: true,
                customData: b
            });
        }
        return list;
    }

    function getTileSpec(tileId) {
        if (!tileId) return null;
        var id = String(tileId);
        if (!isTileSupported(id)) return null;
        var p = catalog.panelRoot;

        if (id === "wifi") {
            var wOn = WifiState.wifiEnabled;
            var wIcon = "wifi-3.svg";
            if (WifiState.ethernetConnected) wIcon = "ethernet.svg";
            else if (!wOn || !WifiState.isConnected) wIcon = "wifi-off.svg";
            else if (WifiState.signalLevel === 1) wIcon = "wifi-1.svg";
            else if (WifiState.signalLevel === 2) wIcon = "wifi-2.svg";
            return {
                id: "wifi",
                title: wOn && WifiState.currentSsid !== "" ? WifiState.currentSsid : I18n.t("applets.wifi.title", "Wi-Fi"),
                subtitle: "",
                iconSource: Theme.iconsPath + wIcon,
                colorizeIcon: true,
                iconRotation: 0,
                active: wOn,
                bgColor: wOn ? catalog.onColor : catalog.offColor,
                fgColor: wOn ? catalog.onTextColor : catalog.offTextColor,
                hasSubmenu: true,
                submenuId: "wifi",
                isElevated: p ? p.morphingCardElevated : false,
                isCustom: false,
                hasSecondaryAction: true
            };
        }

        if (id === "bluetooth") {
            var bOn = p ? p.btEnabled : BluetoothState.enabled;
            return {
                id: "bluetooth",
                title: I18n.t("applets.bluetooth.title", "Bluetooth"),
                subtitle: "",
                iconSource: Theme.iconsPath + (bOn ? "bluetooth-connected.svg" : "bluetooth-off.svg"),
                colorizeIcon: true,
                iconRotation: 0,
                active: bOn,
                bgColor: bOn ? catalog.onColor : catalog.offColor,
                fgColor: bOn ? catalog.onTextColor : catalog.offTextColor,
                hasSubmenu: true,
                submenuId: "bt",
                isElevated: p ? p.morphingBtCardElevated : false,
                isCustom: false,
                hasSecondaryAction: true
            };
        }

        if (id === "nightlight") {
            var nOn = p ? p.nightlightActive : DisplaysState.sunsetEnabled;
            return {
                id: "nightlight",
                title: I18n.t("applets.quicksettings.nightlight", "Luz nocturna"),
                subtitle: p ? p.nightlightSubtitle : "",
                iconSource: Theme.iconsPath + "weather/nightlight.svg",
                colorizeIcon: true,
                iconRotation: nOn ? -45 : 0,
                active: nOn,
                bgColor: nOn ? catalog.onColor : catalog.offColor,
                fgColor: nOn ? catalog.onTextColor : catalog.offTextColor,
                hasSubmenu: false,
                submenuId: "",
                isElevated: false,
                isCustom: false,
                hasSecondaryAction: false
            };
        }

        if (id === "recording") {
            var rOn = RecordingState.recording;
            return {
                id: "recording",
                title: I18n.t("applets.quicksettings.recording", "Grabación"),
                subtitle: "",
                iconSource: Theme.iconsPath + "screen-record.svg",
                colorizeIcon: true,
                iconRotation: 0,
                active: rOn,
                bgColor: rOn ? Qt.rgba(0.92, 0.15, 0.15, 1.0) : catalog.offColor,
                fgColor: rOn ? "#ffffff" : catalog.offTextColor,
                hasSubmenu: true,
                submenuId: "recording",
                isElevated: p ? p.morphingRecordCardElevated : false,
                isCustom: false,
                hasSecondaryAction: true
            };
        }

        if (id === "tray") {
            return {
                id: "tray",
                title: I18n.t("applets.quicksettings.tray", "Bandeja"),
                subtitle: "",
                iconSource: Theme.iconsPath + "tab.svg",
                colorizeIcon: true,
                iconRotation: 0,
                active: false,
                bgColor: catalog.offColor,
                fgColor: catalog.offTextColor,
                hasSubmenu: true,
                submenuId: "tray",
                isElevated: p ? p.morphingTrayCardElevated : false,
                isCustom: false,
                hasSecondaryAction: true
            };
        }

        if (id === "dnd") {
            var dOn = NotificationStore.doNotDisturb;
            return {
                id: "dnd",
                title: I18n.t("applets.quicksettings.dnd", "No molestar"),
                subtitle: "",
                iconSource: Theme.iconsPath + (dOn ? "notifications-off.svg" : "notifications.svg"),
                colorizeIcon: true,
                iconRotation: 0,
                active: dOn,
                bgColor: dOn ? catalog.onColor : catalog.offColor,
                fgColor: dOn ? catalog.onTextColor : catalog.offTextColor,
                hasSubmenu: false,
                submenuId: "",
                isElevated: false,
                isCustom: false,
                hasSecondaryAction: false
            };
        }

        if (id === "gamemode") {
            var gOn = GamemodeService.gamemodeActive;
            return {
                id: "gamemode",
                title: I18n.t("applets.quicksettings.gamemode", "Modo Juego"),
                subtitle: GamemodeService.isLocked ? I18n.t("applets.quicksettings.gamemode_locked", "Por ahorro") : "",
                iconSource: Theme.iconsPath + "joystick.svg",
                colorizeIcon: true,
                iconRotation: 0,
                active: gOn,
                bgColor: gOn ? catalog.onColor : catalog.offColor,
                fgColor: gOn ? catalog.onTextColor : catalog.offTextColor,
                hasSubmenu: false,
                submenuId: "",
                isElevated: false,
                isCustom: false,
                hasSecondaryAction: false
            };
        }

        if (id === "caffeine") {
            var cOn = EnergyConfig.caffeineEnabled;
            return {
                id: "caffeine",
                title: I18n.t("applets.quicksettings.caffeine", "Cafeína"),
                subtitle: "",
                iconSource: Theme.iconsPath + "coffee.svg",
                colorizeIcon: true,
                iconRotation: 0,
                active: cOn,
                bgColor: cOn ? catalog.onColor : catalog.offColor,
                fgColor: cOn ? catalog.onTextColor : catalog.offTextColor,
                hasSubmenu: false,
                submenuId: "",
                isElevated: false,
                isCustom: false,
                hasSecondaryAction: false
            };
        }

        if (id === "powerprofile") {
            var curProf = CpuPowerService.currentProfile;
            var mode = CpuPowerService.modeForKey(curProf);
            var pSub = mode ? (mode.labelKey ? I18n.t(mode.labelKey) : mode.label) : curProf;
            return {
                id: "powerprofile",
                title: I18n.t("applets.quicksettings.power_profile", "Energía"),
                subtitle: pSub || "",
                iconSource: Theme.iconsPath + (mode && mode.icon ? mode.icon : "balance.svg"),
                colorizeIcon: true,
                iconRotation: 0,
                active: false,
                bgColor: catalog.offColor,
                fgColor: catalog.offTextColor,
                hasSubmenu: true,
                submenuId: "powerprofile",
                isElevated: p ? p.morphingPowerCardElevated : false,
                isCustom: false,
                hasSecondaryAction: true
            };
        }

        if (id === "wallpapers") {
            return {
                id: "wallpapers",
                title: I18n.t("applets.quicksettings.wallpapers", "Fondos"),
                subtitle: "",
                iconSource: Theme.iconsPath + "wallpaper.svg",
                colorizeIcon: true,
                iconRotation: 0,
                active: false,
                bgColor: catalog.offColor,
                fgColor: catalog.offTextColor,
                hasSubmenu: false,
                submenuId: "wallpapers",
                isElevated: p ? p.morphingWallpaperCardElevated : false,
                isCustom: false,
                hasSecondaryAction: false
            };
        }

        if (id === "calendar") {
            return {
                id: "calendar",
                title: I18n.t("applets.quicksettings.calendar", "Calendario"),
                subtitle: "",
                iconSource: Theme.iconsPath + "calendar.svg",
                colorizeIcon: true,
                iconRotation: 0,
                active: false,
                bgColor: catalog.offColor,
                fgColor: catalog.offTextColor,
                hasSubmenu: false,
                submenuId: "",
                isElevated: false,
                isCustom: false,
                hasSecondaryAction: false
            };
        }

        if (id === "settings") {
            return {
                id: "settings",
                title: I18n.t("applets.quicksettings.settings", "Ajustes"),
                subtitle: "",
                iconSource: Theme.iconsPath + "settings.svg",
                colorizeIcon: true,
                iconRotation: 0,
                active: false,
                bgColor: catalog.offColor,
                fgColor: catalog.offTextColor,
                hasSubmenu: false,
                submenuId: "",
                isElevated: false,
                isCustom: false,
                hasSecondaryAction: false
            };
        }

        if (id === "lock") {
            return {
                id: "lock",
                title: I18n.t("applets.quicksettings.lock", "Bloquear"),
                subtitle: "",
                iconSource: Theme.iconsPath + "lock.svg",
                colorizeIcon: true,
                iconRotation: 0,
                active: false,
                bgColor: catalog.offColor,
                fgColor: catalog.offTextColor,
                hasSubmenu: false,
                submenuId: "",
                isElevated: false,
                isCustom: false,
                hasSecondaryAction: false
            };
        }

        if (id === "powermenu") {
            return {
                id: "powermenu",
                title: I18n.t("applets.quicksettings.powermenu", "Apagar"),
                subtitle: "",
                iconSource: Theme.iconsPath + "shutdown.svg",
                colorizeIcon: true,
                iconRotation: 0,
                active: false,
                bgColor: catalog.offColor,
                fgColor: catalog.offTextColor,
                hasSubmenu: false,
                submenuId: "",
                isElevated: false,
                isCustom: false,
                hasSecondaryAction: false
            };
        }

        // Botón personalizado creado por el usuario
        var customBtn = SidePanelConfig.customButtonById(id);
        if (customBtn) {
            var st = CustomQuickButtonService.stateFor(id);
            var activeState = !!st.active;
            var resolvedTitle = (st.text && st.text !== "") ? st.text : customBtn.label;
            var resolvedIcon = (st.icon && st.icon !== "") ? st.icon : customBtn.icon;
            return {
                id: id,
                title: resolvedTitle,
                subtitle: st.subtitle || "",
                iconSource: resolveCustomIcon(resolvedIcon),
                colorizeIcon: customBtn.colorizeIcon !== false,
                iconRotation: 0,
                active: activeState,
                bgColor: activeState ? catalog.onColor : catalog.offColor,
                fgColor: activeState ? catalog.onTextColor : catalog.offTextColor,
                hasSubmenu: false,
                submenuId: "",
                isElevated: false,
                isCustom: true,
                hasSecondaryAction: !!(customBtn.onRightClickCommand && customBtn.onRightClickCommand.trim() !== ""),
                customData: customBtn
            };
        }

        return null;
    }

    function triggerPrimary(tileId) {
        if (!tileId) return;
        var id = String(tileId);
        if (!isTileSupported(id)) return;
        var p = catalog.panelRoot;

        if (id === "wifi") {
            if (p) p.toggleWifiRadio();
            return;
        }
        if (id === "bluetooth") {
            BluetoothState.togglePower();
            return;
        }
        if (id === "nightlight") {
            DisplaysState.toggleBlueLightFilter();
            return;
        }
        if (id === "recording") {
            if (RecordingState.recording) {
                RecordingState.stop();
            } else {
                RecordingState.start({
                    "highQuality": RecordingConfig.highQuality,
                    "noAudio": RecordingConfig.noAudio,
                    "useMic": RecordingConfig.useMic
                });
            }
            return;
        }
        if (id === "tray") {
            if (p) p.openMorphMenu("tray");
            return;
        }
        if (id === "dnd") {
            NotificationStore.doNotDisturb = !NotificationStore.doNotDisturb;
            return;
        }
        if (id === "gamemode") {
            if (!GamemodeService.isLocked) {
                GamemodeService.setGamemodeManual(!GamemodeService.gamemodeManual);
            }
            return;
        }
        if (id === "caffeine") {
            EnergyConfig.caffeineEnabled = !EnergyConfig.caffeineEnabled;
            return;
        }
        if (id === "powerprofile") {
            if (p) p.openMorphMenu("powerprofile");
            return;
        }
        if (id === "wallpapers") {
            if (p) p.openWallpaperMenu("");
            return;
        }
        if (id === "calendar") {
            if (p) p.activePage = (p.activePage === 1 ? 0 : 1);
            return;
        }
        if (id === "settings") {
            ConfigAppState.select("sidepanel");
            if (p) p.closeRequested();
            return;
        }
        if (id === "lock") {
            if (p) p.closeRequested();
            Quickshell.execDetached([ConfigIO.shellDir + "/scripts/qs-lock"]);
            return;
        }
        if (id === "powermenu") {
            if (p) p.closeRequested();
            var qmlImport = (Quickshell.env("HOME") || "") + "/.config/quickshell:" + (Quickshell.env("HOME") || "") + "/.config";
            Quickshell.execDetached(["env", "-u", "QS_CONFIG_NAME", "QML_IMPORT_PATH=" + qmlImport, "/usr/bin/qs", "--no-duplicate", "-p", ConfigIO.shellDir + "/modules/wlogout/shell.qml"]);
            return;
        }

        var customBtn = SidePanelConfig.customButtonById(id);
        if (customBtn) {
            CustomQuickButtonService.triggerClick(customBtn, false);
        }
    }

    function triggerSecondary(tileId) {
        if (!tileId) return;
        var id = String(tileId);
        if (!isTileSupported(id)) return;
        var p = catalog.panelRoot;

        if (id === "wifi" && p) { p.openMorphMenu("wifi"); return; }
        if (id === "bluetooth" && p) { p.openMorphMenu("bt"); return; }
        if (id === "recording" && p) { p.openMorphMenu("recording"); return; }
        if (id === "tray" && p) { p.openMorphMenu("tray"); return; }
        if (id === "powerprofile" && p) { p.openMorphMenu("powerprofile"); return; }

        var customBtn = SidePanelConfig.customButtonById(id);
        if (customBtn && customBtn.onRightClickCommand && customBtn.onRightClickCommand.trim() !== "") {
            CustomQuickButtonService.triggerClick(customBtn, true);
        }
    }
}
