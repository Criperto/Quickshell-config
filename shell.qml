// ─────────────────────────────────────────────────────────────────────────────
// shell.qml  —  Raíz del shell de Quickshell
// ─────────────────────────────────────────────────────────────────────────────
//import "./keyboard_layout"

import quickshell 1.0
import "./modules/overview"
import "./modules/settings"
import "./modules/game_overlay"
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
                "│    sidepanel             Alterna SidePanel (vuelve a menú) │",
                "│    sidepanelToggle       Alterna SidePanel (directo)       │",
                "│    wlogout               Menú de sesión                    │",
                "│    launcher              Lanzador de aplicaciones          │",
                "│    clipboard             Historial del portapapeles        │",
                "│    emoji                 Selector de emojis                │",
                "├─ TARGET: mixer ────────────────────────────────────────────┤",
                "│    open                  Abre el mixer de audio            │",
                "├─ TARGET: notes ────────────────────────────────────────────┤",
                "│    toggle                Alterna la app de notas           │",
                "│    open                  Abre o enfoca la app de notas     │",
                "│    close                 Cierra la app de notas            │",
                "│    openNote <slug>       Abre una nota específica          │",
                "│    openPath <ruta>       Abre o previsualiza archivo .md   │",
                "│    previewFile <ruta>    Previsualiza .md en solo lectura  │",
                "│    createNote [titulo]   Crea y abre una nueva nota        │",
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
            Quickshell.execDetached(["/usr/bin/qs", "--no-duplicate", "-p", Quickshell.shellDir.toString().replace("file://", "") + "/modules/wlogout/shell.qml"]);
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
        function setSuperPressed(pressed: bool) { BarStyleConfig.setSuperPressed(pressed); }

        target: "panel"
    }

    // ── IPC: abre mixer según preferencia ─────────────────────────────────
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

    // ── IPC: control de la aplicación de Notas (qs-notes) ─────────────────
    // Uso: qs ipc call notes <funcion> [args]
    //   toggle | open | close | openNote <slug> | openPath <path> | previewFile <path> | createNote [title]
    IpcHandler {
        target: "notes"

        function toggle() {
            AppService.launchNotes("toggle", "")
        }

        function open() {
            AppService.launchNotes("open", "")
        }

        function close() {
            AppService.launchNotes("close", "")
        }

        function openNote(slugOrKey: string) {
            AppService.launchNotes("openNote", slugOrKey || "")
        }

        function openPath(filePath: string) {
            AppService.launchNotes("openPath", filePath || "")
        }

        function previewFile(filePath: string) {
            AppService.launchNotes("previewFile", filePath || "")
        }

        function createNote(title: string) {
            AppService.launchNotes("createNote", title || "")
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


    // Registra el StatusNotifierWatcher en DBus desde el arranque.
    // Antes había un Scope vacío con `readonly property int _trayCount: SystemTray.items.values.length`
    // para forzar la instanciación del servicio SystemTray. Ya no hace falta:
    // SystemTrayApplet (que referencia SystemTray.items) se carga al arranque y
    // dispara la instanciación del servicio por sí solo.

    // ── Applets ──────────────────────────────────────────────────────────────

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

    // ── OSDs ─────────────────────────────────────────────────────────────────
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

    // Askpass GUI para sudo — disparado por SUDO_ASKPASS=~/.config/quickshell/modules/polkit/asksudo.
    SudoAskDialog {
    }

    // SidePanel embebido — abre vía: qs ipc call panel sidepanel
    SidePanel {
        id: sidePanel
    }

}
