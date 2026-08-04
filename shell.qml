// ─────────────────────────────────────────────────────────────────────────────
// shell.qml  —  Raíz del shell de Quickshell
// ─────────────────────────────────────────────────────────────────────────────
//import "./keyboard_layout"

import "."
import "./Overview"
import "./config"
import "./game_overlay"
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

    // ── Tracking de applets ya abiertos (carga diferida con _openedOnce) ────
    // Los applets poco usados (Calendar/Privacy/Recording/Bluetooth) se
    // instancian en un Loader que se activa la primera vez que se abren y
    // permanece activo tras cerrarse (cacheado en RAM para segunda apertura
    // instantánea). Ahorra los Process/Timer/bindings que viven en sus Scopes
    // durante el idle inicial. Mapa nombre→bool.
    property var _openedApplets: ({})

    // ── Auto-reload watch para subcarpetas internas ──────────────────────
    // Quickshell auto-watch solo el shell.qml directo. FileView+watchChanges
    // pierde cambios cuando el editor hace atomic save (write-temp + rename).
    // Solución robusta: inotifywait recursivo + touch shell.qml.
    // (necesita render context — un hijo directo de ShellRoot no pinta Canvas).

    // ── IPC: reload manual sin tocar archivos ──────────────────────────
    // Uso: qs-reload  |  qs-reload --hard
    IpcHandler {
        function reload() {
            Quickshell.reload(false);
        }

        function hardReload() {
            Quickshell.reload(true);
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

        // Uso: qs ipc call shell toggleBlueLightFilter
        function toggleBlueLightFilter() {
            DisplaysState.toggleBlueLightFilter();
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
                "│    wlogout               Menú de sesión                    │",
                "│    launcher              Lanzador de aplicaciones          │",
                "│    clipboard             Historial del portapapeles        │",
                "├─ TARGET: mixer ────────────────────────────────────────────┤",
                "│    open                  Abre el mixer de audio            │",
                "├─ Uso ──────────────────────────────────────────────────────┤",
                "│  qs ipc call <target> <función> [args]                     │",
                "╰────────────────────────────────────────────────────────────╯"
            ].join("\n");
        }

        target: "shell"
    }

    // ── IPC: simular click en cada ícono del MainPanel ─────────────────
    // Uso: qs ipc call panel <funcion>
    //   volume | bluetooth | wifi | tray | notifications | battery
    //   calendar | privacy | mediaplayer | recording | wlogout
    // Cada función reusa la lógica del onClicked: mapToItem del ícono
    // visible y AppletManager.toggle. Si el ícono no está visible (e.g.
    // bluetooth no disponible, batería ausente) la llamada no hace nada.
    IpcHandler {
        function volume() {
            AppletManager.triggerByName("volume");
        }

        function bluetooth() {
            AppletManager.triggerByName("bluetooth");
        }

        function wifi() {
            AppletManager.triggerByName("wifi");
        }

        function tray() {
            AppletManager.triggerByName("tray");
        }

        function battery() {
            AppletManager.triggerByName("battery");
        }

        function calendar() {
            AppletManager.triggerByName("calendar");
        }

        function privacy() {
            AppletManager.triggerByName("privacy");
        }

        function mediaplayer() {
            AppletManager.triggerByName("mediaplayer");
        }

        function recording() {
            AppletManager.triggerByName("recording");
        }

        function notifications() {
            AppletManager.triggerByName("notifications");
            if (AppletManager.isOpen("notifications"))
                NotificationStore.markAllRead();

        }

        function wlogout() {
            wlogoutIpcProc.running = true;
        }

        function launcher() {
            appLauncher.show("")
        }

        function clipboard() {
            appLauncher.showClipboard("")
        }

        function sidepanel() {
            sidePanel.toggle()
        }

        function sidepanelWifi() { sidePanel.openWithSubmenu("wifi") }
        function sidepanelBluetooth() { sidePanel.openWithSubmenu("bluetooth") }
        function sidepanelVolume() { sidePanel.openWithSubmenu("volume") }
        function sidepanelPrivacy() { sidePanel.openWithSubmenu("privacy") }

        target: "panel"
    }

    // ── IPC: Control directo del SidePanel y sus submenús ─────────────────
    // Uso:
    //   qs ipc call panel sidepanel             # Toggle SidePanel
    //   qs ipc call sidepanel wifi / bt / audio / privacy # Abre submenú específico
    //   qs ipc call sidepanel open privacy       # Abre submenú con parámetro
    //   qs ipc call sidepanel toggle / close    # Toggle o cerrar
    IpcHandler {
        target: "sidepanel"

        function open(submenu: string) {
            sidePanel.openWithSubmenu(submenu)
        }

        function close() {
            sidePanel.close()
        }

        function toggle() {
            sidePanel.toggle()
        }

        function wifi() { sidePanel.openWithSubmenu("wifi") }
        function bluetooth() { sidePanel.openWithSubmenu("bluetooth") }
        function bt() { sidePanel.openWithSubmenu("bt") }
        function volume() { sidePanel.openWithSubmenu("volume") }
        function audio() { sidePanel.openWithSubmenu("audio") }
        function privacy() { sidePanel.openWithSubmenu("privacy") }
    }

    // ── IPC: abre mixer según preferencia ─────────────────────────────────
    // Uso: qs ipc call mixer open
    // La lógica de apertura ConfigApp está en configApp.openMixer()
    IpcHandler {
        target: "mixer"

        function open() {
            if (!AudioConfig.useConfigAppForMixer) {
                AppletManager.triggerByName("volume")
                return
            }
            configApp.openMixer()
        }
    }

    // Process dedicado para IPC wlogout (el del MainPanel vive por-pantalla
    // en Variants; uno solo a nivel ShellRoot evita duplicados).
    Process {
        id: wlogoutIpcProc

        command: ["/usr/bin/qs", "--no-duplicate", "-p", Quickshell.shellDir.toString().replace("file://", "") + "/wlogout/shell.qml"]
        running: false
    }

    // Barra superior
    MainPanel {
    }

    // Monitor de WiFi en background
    WifiMonitor {
    }

    // Monitor de LocalSend en background
    LocalSendMonitor {
    }

    // Registra el StatusNotifierWatcher en DBus desde el arranque.
    // Antes había un Scope vacío con `readonly property int _trayCount: SystemTray.items.values.length`
    // para forzar la instanciación del servicio SystemTray. Ya no hace falta:
    // SystemTrayApplet (que referencia SystemTray.items) se carga al arranque y
    // dispara la instanciación del servicio por sí solo.

    // ── Applets ──────────────────────────────────────────────────────────────
    BatteryApplet {
    }

    // BluetoothApplet — carga diferida (_openedOnce). El Scope vive tras la
    // primera apertura; el PanelWindow del popup se recrea cada apertura vía
    // el LazyLoader interno de AppletPopup.
    Loader {
        active: AppletManager.isOpen("bluetooth") || shellRoot._openedApplets["bluetooth"] === true
        sourceComponent: BluetoothApplet {}
        onLoaded: {
            var o = shellRoot._openedApplets
            o["bluetooth"] = true
            shellRoot._openedApplets = o
        }
    }

    // CalendarApplet — carga diferida (_openedOnce).
    Loader {
        active: AppletManager.isOpen("calendar") || shellRoot._openedApplets["calendar"] === true
        sourceComponent: CalendarApplet {}
        onLoaded: {
            var o = shellRoot._openedApplets
            o["calendar"] = true
            shellRoot._openedApplets = o
        }
    }

    // MediaPlayerApplet — carga diferida (_openedOnce).
    Loader {
        active: AppletManager.isOpen("mediaplayer") || shellRoot._openedApplets["mediaplayer"] === true
        sourceComponent: MediaPlayerApplet {}
        onLoaded: {
            var o = shellRoot._openedApplets
            o["mediaplayer"] = true
            shellRoot._openedApplets = o
        }
    }

    // NotificationApplet — carga diferida (_openedOnce).
    Loader {
        active: AppletManager.isOpen("notifications") || shellRoot._openedApplets["notifications"] === true
        sourceComponent: NotificationApplet {}
        onLoaded: {
            var o = shellRoot._openedApplets
            o["notifications"] = true
            shellRoot._openedApplets = o
        }
    }

    OverviewApplet {
    }

    ConfigApp {
        id: configApp
    }

    GameOverlayApplet {
    }

    // PrivacyApplet — carga diferida (_openedOnce).
    Loader {
        active: AppletManager.isOpen("privacy") || shellRoot._openedApplets["privacy"] === true
        sourceComponent: PrivacyApplet {}
        onLoaded: {
            var o = shellRoot._openedApplets
            o["privacy"] = true
            shellRoot._openedApplets = o
        }
    }

    // RecordingApplet — carga diferida (_openedOnce).
    Loader {
        active: AppletManager.isOpen("recording") || shellRoot._openedApplets["recording"] === true
        sourceComponent: RecordingApplet {}
        onLoaded: {
            var o = shellRoot._openedApplets
            o["recording"] = true
            shellRoot._openedApplets = o
        }
    }

    SystemTrayApplet {
    }

    // VolumeApplet — carga diferida (_openedOnce).
    Loader {
        active: AppletManager.isOpen("volume") || shellRoot._openedApplets["volume"] === true
        sourceComponent: VolumeApplet {}
        onLoaded: {
            var o = shellRoot._openedApplets
            o["volume"] = true
            shellRoot._openedApplets = o
        }
    }

    // WifiApplet — carga diferida (_openedOnce).
    Loader {
        active: AppletManager.isOpen("wifi") || shellRoot._openedApplets["wifi"] === true
        sourceComponent: WifiApplet {}
        onLoaded: {
            var o = shellRoot._openedApplets
            o["wifi"] = true
            shellRoot._openedApplets = o
        }
    }

    // ── OSDs ─────────────────────────────────────────────────────────────────
    NotificationOsd {
    }

    UnifiedOsd {
    }

    // Capa de wallpaper con parallax opcional. Pinta sobre awww en WlrLayer.Bottom.
    Background {
    }

    // Subcarpetas internas (primera letra mayúscula): Singletons/, Applets/,
    // Osd/, Services/, Overview/, launcher/ (AppLauncher embebido).
    // También MainPanel.qml y Theme.qml en raíz.
    // MediaColorSource se instancia dentro del PanelWindow primario de MainPanel

    // Lanzador de aplicaciones — embebido en el shell, precargado al arranque.
    // Caché + procesos auxiliares se cargan 1× al iniciar el shell. Apertura
    // instantánea (toggle de PanelWindow.visible).
    // Trigger: qs ipc call panel launcher
    AppLauncher {
        id: appLauncher
    }

    // Dock — apps abiertas + fijadas. Una instancia por pantalla via Variants,
    // filtrado por workspace activo de cada monitor. Config en DockConfig.
    Dock {
    }

    // Polkit authentication agent — embebido, siempre disponible.
    // Reemplaza polkit-gnome del autostart.conf de Hyprland.
    PolkitDialog {
    }

    // Askpass GUI para sudo — disparado por SUDO_ASKPASS=~/.config/quickshell/polkit/asksudo.
    SudoAskDialog {
    }

    // SidePanel embebido — abre vía: qs ipc call panel sidepanel
    SidePanel {
        id: sidePanel
    }

}
