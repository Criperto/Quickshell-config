// ShellIpcRouter.qml — Enrutador centralizado de handlers IPC del shell ("shell", "panel", "mixer")

import CripertoShell 1.0
import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: router

    required property var shellRoot
    readonly property var sidePanel: shellRoot ? shellRoot.sidePanelRef : null
    readonly property var wlogoutApplet: shellRoot ? shellRoot.wlogoutAppletRef : null
    readonly property var appLauncher: shellRoot ? shellRoot.appLauncherRef : null
    readonly property var configApp: shellRoot ? shellRoot.configAppRef : null

    function _toBool(val): bool {
        return val === true || val === "true" || val === 1 || val === "1";
    }

    function _colorToHex(c): string {
        if (!c) return "#000000";
        var r = Math.round(c.r * 255).toString(16).padStart(2, '0');
        var g = Math.round(c.g * 255).toString(16).padStart(2, '0');
        var b = Math.round(c.b * 255).toString(16).padStart(2, '0');
        return "#" + r + g + b;
    }

    function _openSubmenuAndMarkRead(submenu: string, arg: string) {
        if (router.sidePanel) {
            if (arg !== undefined && arg !== "") {
                router.sidePanel.openWithSubmenu(submenu, arg);
            } else {
                router.sidePanel.openWithSubmenu(submenu);
            }
        }
        NotificationStore.markAllRead();
    }

    Process {
        id: welcomePidWatcher
        property int watchedPid: 0
        running: false
        onExited: (code, status) => {
            var deadPid = welcomePidWatcher.watchedPid;
            welcomePidWatcher.watchedPid = 0;
            if (deadPid <= 0) return;

            if (BarStyleConfig.forceHidden) BarStyleConfig.forceHidden = false;
            if (DockConfig.forceHidden) DockConfig.forceHidden = false;
            if (DesktopHideService.windowsHidden) DesktopHideService.restoreWindows();
            OverlayManager.releaseBlocker("welcome");

            var runtimeDir = Quickshell.env("XDG_RUNTIME_DIR");
            var lockPath = runtimeDir
                ? (runtimeDir + "/qs-welcome.lock")
                : ("/dev/shm/qs-welcome-" + (Quickshell.env("USER") || "user") + ".lock");
            Quickshell.execDetached([
                "/bin/sh", "-c",
                "L=\"$1\"; P=\"$2\"; if [ -f \"$L\" ] && [ \"$(cat \"$L\" 2>/dev/null)\" = \"$P\" ]; then rm -f \"$L\"; fi",
                "_", lockPath, String(deadPid)
            ]);
        }
    }

    function _stopWelcomeMode() {
        welcomePidWatcher.watchedPid = 0;
        if (welcomePidWatcher.running) welcomePidWatcher.running = false;
        if (BarStyleConfig.forceHidden) BarStyleConfig.forceHidden = false;
        if (DockConfig.forceHidden) DockConfig.forceHidden = false;
        if (DesktopHideService.windowsHidden) DesktopHideService.restoreWindows();
        OverlayManager.releaseBlocker("welcome");
    }

    Component.onDestruction: {
        welcomePidWatcher.watchedPid = 0;
        welcomePidWatcher.running = false;
        OverlayManager.releaseBlocker("welcome");
    }

    // Reload manual via IPC: qs-reload | qs-reload --hard
    IpcHandler {
        target: "shell"

        function reload(): string {
            if (!router.shellRoot) return "Shell root unavailable";
            return router.shellRoot.reload();
        }

        function hardReload(): string {
            if (!router.shellRoot) return "Shell root unavailable";
            return router.shellRoot.hardReload();
        }

        function notifyBlockedReload(mode: string): string {
            if (!router.shellRoot) return "unlocked";
            return router.shellRoot.notifyBlockedReload(mode);
        }

        function clearAllNotifications() {
            NotificationStore.clearAll();
        }

        function dismissNotification(nid: int) {
            NotificationStore.dismissNotif(nid);
        }

        function toggleDnd() {
            NotificationStore.doNotDisturb = !NotificationStore.doNotDisturb;
        }

        function getDndActive(): bool {
            return NotificationStore.doNotDisturb;
        }

        function getNotificationState(): string {
            return JSON.stringify({
                "doNotDisturb": NotificationStore.doNotDisturb,
                "unreadCount": NotificationStore.unreadCount,
                "totalCount": NotificationStore.model ? NotificationStore.model.count : 0,
                "accentColor": router._colorToHex(Theme.accent),
                "mutedColor": router._colorToHex(Theme.muted),
                "textColor": router._colorToHex(Theme.text)
            });
        }

        function getLockNotifications(): string {
            var items = (typeof NotificationStore.getSnapshotList === "function") ? NotificationStore.getSnapshotList() : [];
            return JSON.stringify({
                "doNotDisturb": NotificationStore.doNotDisturb,
                "unreadCount": NotificationStore.unreadCount,
                "totalCount": items.length,
                "items": items
            });
        }

        function getConfigModules(): string {
            var result = [];
            var categories = ConfigRegistry.categories;
            for (var i = 0; i < categories.length; i++) {
                var mods = categories[i].modules;
                for (var j = 0; j < mods.length; j++) {
                    var m = mods[j];
                    result.push({
                        "id": m.id,
                        "title": m.title || m.id,
                        "icon": m.icon || "settings.svg"
                    });
                }
            }
            return JSON.stringify(result);
        }

        function selectConfigModule(moduleId: string) {
            ConfigAppState.select(moduleId);
        }

        function setCpuGovernor(governor: string) {
            CpuPowerService.setGovernor(governor);
        }

        function getCpuGovernor(): string {
            return CpuPowerService.currentGovernor;
        }

        function setPowerProfile(profile: string) {
            CpuPowerService.setProfile(profile);
        }

        function getPowerProfile(): string {
            return CpuPowerService.currentProfile;
        }

        function getAvailablePowerProfiles(): string {
            return JSON.stringify(CpuPowerService.availableProfiles);
        }

        // Uso: qs ipc call shell toggleBlueLightFilter
        function toggleBlueLightFilter() {
            DisplaysState.toggleBlueLightFilter();
        }

        // Oculta/muestra temporalmente barra y dock ignorando autoHide (runtime-only; vuelve a false en reload/reinicio).
        // Uso: qs ipc call shell setBarAndDockHidden true|false
        function setBarAndDockHidden(hidden: bool) {
            var h = router._toBool(hidden);
            if (BarStyleConfig.forceHidden !== h) BarStyleConfig.forceHidden = h;
            if (DockConfig.forceHidden !== h) DockConfig.forceHidden = h;
        }

        // Fija una app en el dock desde módulos externos (ej. WelcomeAppsPage).
        // Uso: qs -c CripertoShell ipc call shell pinDockApp <desktopIdSinExtension>
        function pinDockApp(appId: string): bool {
            if (!appId || appId.trim() === "") return false;
            var cleanId = appId.trim().replace(/\.desktop$/i, "");
            if (DockConfig.isPinned(cleanId)) return true;
            return DockConfig.pin(cleanId);
        }

        // Reemplaza en el dock cualquiera de los IDs previos (CSV) por el nuevo ID, o lo fija si no estaba.
        // Uso: qs -c CripertoShell ipc call shell replaceOrPinDockApp "org.gnome.Nautilus,thunar" "org.kde.dolphin"
        function replaceOrPinDockApp(oldIdsCsv: string, newAppId: string): bool {
            if (!newAppId || newAppId.trim() === "") return false;
            var oldIds = (oldIdsCsv && oldIdsCsv.trim() !== "")
                ? oldIdsCsv.split(",").map(function(s) { return s.trim(); }).filter(function(s) { return s !== ""; })
                : [];
            return DockConfig.replaceOrPin(oldIds, newAppId.trim());
        }

        function getBarAndDockHidden(): bool {
            return BarStyleConfig.forceHidden && DockConfig.forceHidden;
        }

        // Oculta/restaura temporalmente las ventanas reutilizando DesktopHideService (mismo patrón que WallpaperSelector).
        function setWindowsHidden(hidden: bool) {
            var h = router._toBool(hidden);
            if (h) DesktopHideService.hideWindows();
            else DesktopHideService.restoreWindows();
        }

        // Modo completo para `modules/welcome`: oculta barra, dock y ventanas, y vigila el PID para restaurar todo aunque muera por kill.
        function setWelcomeMode(active: bool, ownerPid: int) {
            var a = router._toBool(active);
            if (a) {
                OverlayManager.acquireBlocker("welcome", OverlayManager.tierSystem);
                if (!BarStyleConfig.forceHidden) BarStyleConfig.forceHidden = true;
                if (!DockConfig.forceHidden) DockConfig.forceHidden = true;
                DesktopHideService.hideWindows();
                if (ownerPid > 1) {
                    welcomePidWatcher.watchedPid = 0;
                    welcomePidWatcher.running = false;
                    welcomePidWatcher.watchedPid = ownerPid;
                    welcomePidWatcher.command = ["tail", "--pid=" + String(ownerPid), "-f", "/dev/null"];
                    welcomePidWatcher.running = true;
                }
            } else {
                router._stopWelcomeMode();
            }
        }

        // Marca el asistente de bienvenida como completado en welcome.conf (showOnBoot = false).
        function markWelcomeDone() {
            WelcomeConfig.markCompleted();
        }

        // Uso: qs ipc call shell help
        function help(): string {
            return [
                "╭─ QS IPC CALLS ─────────────────────────────────────────────╮",
                "│                                                            │",
                "├─ TARGET: shell ────────────────────────────────────────────┤",
                "│    help                  Muestra esta ayuda                │",
                "│    reload                Recarga el shell (suave)          │",
                "│    hardReload            Recarga el shell (completa)       │",
                "│    clearAllNotifications Limpia todas las notificaciones   │",
                "│    toggleDnd             Activa/desactiva No Molestar      │",
                "│    selectConfigModule    Abre un módulo del Config App     │",
                "│    toggleBlueLightFilter Activa/desactiva filtro luz azul  │",
                "│    setBarAndDockHidden   Oculta/muestra barra y dock       │",
                "│    getBarAndDockHidden   Consulta si barra/dock ocultos    │",
                "│    setPowerProfile       Fija perfil (power-saver/balanced)│",
                "│    getPowerProfile       Consulta perfil de energía activo │",
                "│    getAvailablePowerProfiles Lista perfiles soportados     │",
                "├─ TARGET: panel ────────────────────────────────────────────┤",
                "│    volume                Applet de volumen                 │",
                "│    bluetooth             Applet de Bluetooth               │",
                "│    wifi                  Applet de WiFi                    │",
                "│    tray                  System Tray                       │",
                "│    battery               Applet de batería                 │",
                "│    calendar              Calendario                        │",
                "│    privacy               Applet de privacidad              │",
                "│    mediaplayer           Reproductor de medios             │",
                "│    recording             Applet de grabación               │",
                "│    notifications         Notificaciones (marca como leídas)│",
                "│    sidepanel             Alterna SidePanel (vuelve a menú) │",
                "│    sidepanelToggle       Alterna SidePanel (directo)       │",
                "│    wlogout               Menú de sesión                    │",
                "│    launcher              Lanzador de aplicaciones          │",
                "│    clipboard             Historial del portapapeles        │",
                "│    emoji                 Selector de emojis                │",
                "│    windows               Buscador de ventanas abiertas     │",
                "│    files                 Explorador rápido de archivos (~) │",
                "│    toggleBarEditMode     Alterna modo edición de la barra  │",
                "│    setBarEditMode <bool> Activa/desactiva modo edición     │",
                "│    applyLayoutPreset <n> Aplica preset de layout de barra  │",
                "├─ TARGET: wlogout ──────────────────────────────────────────┤",
                "│    open / close / toggle Abre, cierra o alterna menú sesión│",
                "│    openAction <id>       Abre pre-armando shutdown/suspend │",
                "│    isOpen                Consulta si está abierto          │",
                "├─ TARGET: customLauncher ───────────────────────────────────┤",
                "│    open / refresh        Abre o actualiza con JSON CUSTOM_*│",
                "│    close                 Cierra el lanzador genérico       │",
                "│    isActive              Consulta si está abierto          │",
                "├─ TARGET: mixer ────────────────────────────────────────────┤",
                "│    open                  Abre el mixer de audio            │",
                "├─ Uso ──────────────────────────────────────────────────────┤",
                "│  qs ipc call <target> <función> [args]                     │",
                "╰────────────────────────────────────────────────────────────╯"
            ].join("\n");
        }
    }

    // IPC: simular click en cada ícono del MainPanel
    // Uso: qs ipc call panel <funcion>
    //   volume | bluetooth | wifi | tray | notifications | battery
    //   calendar | privacy | mediaplayer | recording | wlogout
    // Handlers IPC para controlar la barra y el sidepanel desde scripts/teclas.
    IpcHandler {
        target: "panel"

        function volume() {
            router._openSubmenuAndMarkRead("volume");
        }

        function bluetooth() {
            if (router.sidePanel) router.sidePanel.openWithSubmenu("bluetooth");
        }

        function wifi() {
            if (router.sidePanel) router.sidePanel.openWithSubmenu("wifi");
        }

        function battery() {
            if (router.sidePanel) router.sidePanel.openWithSubmenu("battery");
        }

        function calendar() {
            if (router.sidePanel) router.sidePanel.openWithSubmenu("calendar");
        }

        function privacy() {
            if (router.sidePanel) router.sidePanel.openWithSubmenu("privacy");
        }

        function mediaplayer() {
            MediaPlayerState.toggle();
        }

        function recording() {
            router._openSubmenuAndMarkRead("recording");
        }

        function notifications() {
            router._openSubmenuAndMarkRead("notifications");
        }

        function wlogout() {
            if (router.wlogoutApplet) router.wlogoutApplet.toggle();
        }

        function launcher() {
            if (router.appLauncher) router.appLauncher.show("");
        }

        function clipboard() {
            if (router.appLauncher) router.appLauncher.showClipboard("");
        }

        function emoji() {
            if (router.appLauncher) router.appLauncher.showEmoji("");
        }

        function windows() {
            if (router.appLauncher) router.appLauncher.showWindows("");
        }

        function files() {
            if (router.appLauncher) router.appLauncher.showFiles("");
        }

        function sidepanel() {
            if (router.sidePanel) router.sidePanel.toggle();
            NotificationStore.markAllRead();
        }

        function sidepanelToggle() {
            if (router.sidePanel) router.sidePanel.toggleDirect();
            NotificationStore.markAllRead();
        }

        function sidepanelWifi() { router._openSubmenuAndMarkRead("wifi"); }
        function sidepanelBluetooth() { router._openSubmenuAndMarkRead("bluetooth"); }
        function sidepanelVolume() { router._openSubmenuAndMarkRead("volume"); }
        function sidepanelPrivacy() { router._openSubmenuAndMarkRead("privacy"); }
        function sidepanelCalendar() { router._openSubmenuAndMarkRead("calendar"); }
        function sidepanelRecording() { router._openSubmenuAndMarkRead("recording"); }
        function sidepanelTray() { router._openSubmenuAndMarkRead("tray"); }
        function sidepanelTrayApp(appKey: string) { router._openSubmenuAndMarkRead("tray", appKey); }
        function tray() { sidepanelTray(); }
        function sidepanelWallpapers() { router._openSubmenuAndMarkRead("wallpapers"); }
        function sidepanelWallpapersWithProvider(provider: string) { router._openSubmenuAndMarkRead("wallpapers", provider); }
        function setSuperPressed(pressed: bool) { BarStyleConfig.setSuperPressed(pressed); }
        function toggleBarEditMode() { BarStyleConfig.editMode = !BarStyleConfig.editMode; }
        function setBarEditMode(active: bool) { BarStyleConfig.editMode = router._toBool(active); }
        function applyLayoutPreset(name: string): bool { return LayoutPresetService.applyPreset(name); }
    }

    // IPC: abre mixer según preferencia
    // Uso: qs ipc call mixer open
    // La lógica de apertura ConfigApp está en configApp.openMixer()
    IpcHandler {
        target: "mixer"

        function open() {
            if (!AudioConfig.useConfigAppForMixer) {
                router._openSubmenuAndMarkRead("volume");
                return;
            }
            if (router.configApp) router.configApp.openMixer();
        }
    }
}
