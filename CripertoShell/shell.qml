// shell.qml — Raíz del shell de Quickshell
//import "./keyboard_layout"

import CripertoShell 1.0
import "./modules/overview"
import "./modules/settings"
import "./modules/game_overlay"
import "./modules/lockscreen"
import "./modules/wlogout"
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import Quickshell.Widgets

ShellRoot {
    id: shellRoot

    // Desactivar el auto-reload automático al modificar archivos .qml
    // El reload ahora se realiza exclusivamente vía IPC (qs-reload o qs ipc call shell reload)
    settings.watchFiles: false

    // Tracking de applets ya abiertos (carga diferida con _openedOnce)
    // Los applets poco usados (Calendar/Privacy/Recording/Bluetooth) se
    // instancian en un Loader que se activa la primera vez que se abren y
    // permanece activo tras cerrarse (cacheado en RAM para segunda apertura
    // instantánea). Ahorra los Process/Timer/bindings que viven en sus Scopes
    // durante el idle inicial. Mapa nombre→bool.
    property var _openedApplets: ({})
    property string _blockedReloadMode: ""
    property bool _welcomeBootChecked: false

    Timer {
        id: welcomeAutoLaunchTimer
        interval: 500
        repeat: false
        onTriggered: {
            Quickshell.execDetached(["qs", "-p", ConfigIO.shellDir + "/modules/welcome/shell.qml"]);
        }
    }

    function _maybeLaunchWelcome() {
        if (shellRoot._welcomeBootChecked || !WelcomeConfig.ready) return;
        shellRoot._welcomeBootChecked = true;
        if (WelcomeConfig.showOnBoot && Quickshell.env("QS_DISABLE_WELCOME") !== "1") {
            welcomeAutoLaunchTimer.restart();
        }
    }

    Connections {
        target: WelcomeConfig
        function onReadyChanged() {
            shellRoot._maybeLaunchWelcome();
        }
    }

    Component.onCompleted: {
        shellRoot._maybeLaunchWelcome();
    }

    Timer {
        id: blockedReloadNotifyTimer
        interval: 400
        repeat: false
        onTriggered: {
            if (lockscreenApplet.isLocked || shellRoot._blockedReloadMode === "") return;
            var mode = shellRoot._blockedReloadMode;
            shellRoot._blockedReloadMode = "";
            blockedReloadNotifyProc.running = false;
            blockedReloadNotifyProc.pendingMode = mode;
            blockedReloadNotifyProc.selectedAction = "";
            blockedReloadNotifyProc.command = [
                "notify-send",
                "--urgency=low",
                "--app-name=" + I18n.t("common.system", "System"),
                "--icon=view-refresh-symbolic",
                "--action=reload=" + I18n.t("lockscreen.reload_blocked.action", "Reload shell"),
                I18n.t("lockscreen.reload_blocked.title", "Shell reload blocked"),
                I18n.t("lockscreen.reload_blocked.body", "A shell reload was attempted while the session was locked and was cancelled.")
            ];
            blockedReloadNotifyProc.running = true;
        }
    }

    Process {
        id: blockedReloadNotifyProc
        property string pendingMode: "reload"
        property string selectedAction: ""
        running: false
        stdout: SplitParser {
            onRead: line => {
                if (line && line.trim() === "reload") {
                    blockedReloadNotifyProc.selectedAction = "reload";
                }
            }
        }
        onExited: (code, status) => {
            var act = blockedReloadNotifyProc.selectedAction;
            var mode = blockedReloadNotifyProc.pendingMode;
            blockedReloadNotifyProc.selectedAction = "";
            if (act === "reload" && !lockscreenApplet.isLocked) {
                if (mode === "restart") {
                    Quickshell.execDetached(["qs-reload", "--restart"]);
                } else {
                    Quickshell.reload(mode === "hardReload");
                }
            }
        }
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

            var runtimeDir = Quickshell.env("XDG_RUNTIME_DIR");
            var lockPath = runtimeDir
                ? (runtimeDir + "/qs-welcome.lock")
                : ("/dev/shm/qs-welcome-" + (Quickshell.env("USER") || "user") + ".lock");
            Quickshell.execDetached([
                "/bin/sh", "-c",
                "L='$1'; P='$2'; if [ -f \"$L\" ] && [ \"$(cat \"$L\" 2>/dev/null)\" = \"$P\" ]; then rm -f \"$L\"; fi",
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
    }

    Component.onDestruction: {
        blockedReloadNotifyProc.running = false;
        welcomePidWatcher.watchedPid = 0;
        welcomePidWatcher.running = false;
    }

    // Reload manual via IPC: qs-reload | qs-reload --hard
    IpcHandler {
        function reload(): string {
            if (lockscreenApplet.isLocked) {
                shellRoot._blockedReloadMode = "reload";
                console.warn("[Shell] No se puede recargar con la pantalla bloqueada.");
                return "No se puede recargar con la pantalla bloqueada, esperar.";
            }
            Quickshell.reload(false);
            return "OK";
        }

        function hardReload(): string {
            if (lockscreenApplet.isLocked) {
                shellRoot._blockedReloadMode = "hardReload";
                console.warn("[Shell] No se puede recargar con la pantalla bloqueada.");
                return "No se puede recargar con la pantalla bloqueada, esperar.";
            }
            Quickshell.reload(true);
            return "OK";
        }

        function notifyBlockedReload(mode: string): string {
            if (lockscreenApplet.isLocked) {
                shellRoot._blockedReloadMode = (mode && mode !== "") ? mode : "reload";
                return "queued";
            }
            return "unlocked";
        }

        function clearAllNotifications() {
            NotificationStore.clearAll();
        }

        function toggleDnd() {
            NotificationStore.doNotDisturb = !NotificationStore.doNotDisturb;
        }

        function getDndActive(): bool {
            return NotificationStore.doNotDisturb;
        }

        function getNotificationState(): string {
            var dnd = NotificationStore.doNotDisturb;
            var unread = NotificationStore.unreadCount;
            
            function colorToHex(c) {
                var r = Math.round(c.r * 255).toString(16).padStart(2, '0');
                var g = Math.round(c.g * 255).toString(16).padStart(2, '0');
                var b = Math.round(c.b * 255).toString(16).padStart(2, '0');
                return "#" + r + g + b;
            }

            var accent = colorToHex(Theme.accent);
            var muted = colorToHex(Theme.muted);
            var text = colorToHex(Theme.text);

            return JSON.stringify({
                "doNotDisturb": dnd,
                "unreadCount": unread,
                "accentColor": accent,
                "mutedColor": muted,
                "textColor": text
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
            var h = (hidden === true || hidden === "true" || hidden === 1 || hidden === "1");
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
            var h = (hidden === true || hidden === "true" || hidden === 1 || hidden === "1");
            if (h) DesktopHideService.hideWindows();
            else DesktopHideService.restoreWindows();
        }

        // Modo completo para `modules/welcome`: oculta barra, dock y ventanas, y vigila el PID para restaurar todo aunque muera por kill.
        function setWelcomeMode(active: bool, ownerPid: int) {
            var a = (active === true || active === "true" || active === 1 || active === "1");
            if (a) {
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
                shellRoot._stopWelcomeMode();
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
                "├─ TARGET: wlogout ──────────────────────────────────────────┤",
                "│    open / close / toggle Abre, cierra o alterna menú sesión│",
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

        target: "shell"
    }

    // IPC: simular click en cada ícono del MainPanel
    // Uso: qs ipc call panel <funcion>
    //   volume | bluetooth | wifi | tray | notifications | battery
    //   calendar | privacy | mediaplayer | recording | wlogout
    // Handlers IPC para controlar la barra y el sidepanel desde scripts/teclas.
    IpcHandler {
        function volume() {
            sidePanel.openWithSubmenu("volume");
            NotificationStore.markAllRead();
        }

        function bluetooth() {
            sidePanel.openWithSubmenu("bluetooth");
        }

        function wifi() {
            sidePanel.openWithSubmenu("wifi");
        }

        function tray() {
        }

        function battery() {
            sidePanel.openWithSubmenu("battery");
        }

        function calendar() {
            sidePanel.openWithSubmenu("calendar");
        }

        function privacy() {
            sidePanel.openWithSubmenu("privacy");
        }

        function mediaplayer() {
            MediaPlayerState.toggle();
        }

        function recording() {
            sidePanel.openWithSubmenu("recording");
            NotificationStore.markAllRead();
        }

        function notifications() {
            sidePanel.openWithSubmenu("notifications");
            NotificationStore.markAllRead();
        }

        function wlogout() {
            wlogoutApplet.toggle();
        }

        function launcher() {
            appLauncher.show("")
        }

        function clipboard() {
            appLauncher.showClipboard("")
        }

        function emoji() {
            appLauncher.showEmoji("")
        }

        function sidepanel() {
            sidePanel.toggle()
            NotificationStore.markAllRead()
        }

        function sidepanelToggle() {
            sidePanel.toggleDirect()
            NotificationStore.markAllRead()
        }

        function sidepanelWifi() { sidePanel.openWithSubmenu("wifi"); NotificationStore.markAllRead() }
        function sidepanelBluetooth() { sidePanel.openWithSubmenu("bluetooth"); NotificationStore.markAllRead() }
        function sidepanelVolume() { sidePanel.openWithSubmenu("volume"); NotificationStore.markAllRead() }
        function sidepanelPrivacy() { sidePanel.openWithSubmenu("privacy"); NotificationStore.markAllRead() }
        function sidepanelCalendar() { sidePanel.openWithSubmenu("calendar"); NotificationStore.markAllRead() }
        function sidepanelRecording() { sidePanel.openWithSubmenu("recording"); NotificationStore.markAllRead() }
        function sidepanelTray() { sidePanel.openWithSubmenu("tray"); NotificationStore.markAllRead() }
        function sidepanelWallpapers() { sidePanel.openWithSubmenu("wallpapers"); NotificationStore.markAllRead() }
        function sidepanelWallpapersWithProvider(provider: string) { sidePanel.openWithSubmenu("wallpapers", provider); NotificationStore.markAllRead() }
        function setSuperPressed(pressed: bool) { BarStyleConfig.setSuperPressed(pressed); }

        target: "panel"
    }

    // IPC: abre mixer según preferencia
    // Uso: qs ipc call mixer open
    // La lógica de apertura ConfigApp está en configApp.openMixer()
    IpcHandler {
        target: "mixer"

        function open() {
            if (!AudioConfig.useConfigAppForMixer) {
                sidePanel.openWithSubmenu("volume")
                NotificationStore.markAllRead()
                return
            }
            configApp.openMixer()
        }
    }

    // Barra superior
    MainPanel {
    }

    // Monitor de WiFi en background
    WifiMonitor {
    }

    // Monitor de Bluetooth en background (reconciliación y detección de wake/suspend)
    BluetoothMonitor {
    }

    // Monitor de dispositivos USB en background (udevadm + detección de wake/suspend)
    UsbMonitor {
    }


    // Registra el StatusNotifierWatcher en DBus desde el arranque.
    // Antes había un Scope vacío con `readonly property int _trayCount: SystemTray.items.values.length`
    // para forzar la instanciación del servicio SystemTray. Ya no hace falta:
    // SystemTrayApplet (que referencia SystemTray.items) se carga al arranque y
    // dispara la instanciación del servicio por sí solo.

    // Applets

    // MediaPlayer — precargado al arranque para expansiones instantáneas desde la barra.
    MediaPlayer {
    }

    OverviewApplet {
    }

    ConfigApp {
        id: configApp
    }

    GameOverlayApplet {
    }

    // OSDs
    NotificationOsd {
    }

    UnifiedOsd {
    }

    // Capa de wallpaper con parallax opcional en WlrLayer.Bottom.
    Background {
    }

    // Subcarpetas internas (primera letra mayúscula): Singletons/, Applets/,
    // Services/, Overview/, modules/ (bar, launcher, osd, polkit, overview, sidepanel).
    // También MainPanel.qml y Theme.qml en raíz.

    // Cascarón visual único compartido entre AppLauncher y CustomLauncher:
    // permite cambiar entre apps/clipboard/emoji y menús custom sin cerrar ni
    // recrear la ventana de fondo.
    LauncherCardShell {
        id: launcherShell
        sharedHost: true
    }

    // Lanzador de aplicaciones — embebido en el shell, precargado al arranque.
    // Caché + procesos auxiliares se cargan 1× al iniciar el shell. Apertura
    // instantánea (toggle de PanelWindow.visible).
    // Trigger: qs ipc call panel launcher
    AppLauncher {
        id: appLauncher
        sharedShell: launcherShell
    }

    // Lanzador genérico residente (reemplazo dmenu/rofi) — apertura instantánea
    // vía socket UNIX ($XDG_RUNTIME_DIR/qs-custom-launcher.sock) o IPC customLauncher.
    CustomLauncher {
        id: customLauncher
        sharedShell: launcherShell
    }

    // Dock — apps abiertas + fijadas. Una instancia por pantalla via Variants,
    // filtrado por workspace activo de cada monitor. Config en DockConfig.
    Dock {
    }

    // Polkit authentication agent — embebido, siempre disponible.
    // Reemplaza polkit-gnome del autostart.conf de Hyprland.
    PolkitDialog {
    }

    // Askpass GUI para sudo — disparado por SUDO_ASKPASS=~/.config/quickshell/modules/polkit/asksudo.
    SudoAskDialog {
    }

    // SidePanel embebido — abre vía: qs ipc call panel sidepanel
    SidePanel {
        id: sidePanel
    }

    // Lockscreen residente embebido — dispara vía: qs -c CripertoShell ipc call lockscreen lock
    LockscreenApplet {
        id: lockscreenApplet
        onIsLockedChanged: {
            if (!isLocked && shellRoot._blockedReloadMode !== "") {
                blockedReloadNotifyTimer.restart();
            } else if (isLocked) {
                blockedReloadNotifyTimer.stop();
            }
        }
    }

    // Menú de sesión residente embebido — LazyLoader bajo demanda (IPC: wlogout / panel wlogout)
    WLogoutApplet {
        id: wlogoutApplet
        blocked: lockscreenApplet.isLocked
    }

    Connections {
        target: SidePanelConfig
        function onRequestWlogout() {
            wlogoutApplet.open();
        }
    }

    // Selector de área residente embebido — socket $XDG_RUNTIME_DIR/qs-slurp.sock
    SlurpApplet {
    }

    // Servicio en segundo plano para gestión de energía, inactividad e inhibidores
    readonly property var _powerManager: PowerManagementService

}
