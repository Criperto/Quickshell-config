// shell.qml — Raíz del shell de Quickshell

import CripertoShell 1.0
import "./modules/overview"
import "./modules/settings"
import "./modules/game_overlay"
import "./modules/lockscreen"
import "./modules/wlogout"
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.SystemTray

ShellRoot {
    id: root

    // Desactivar el auto-reload automático al modificar archivos .qml
    // El reload ahora se realiza exclusivamente vía IPC (qs-reload o qs ipc call shell reload)
    settings.watchFiles: false

    property string _blockedReloadMode: ""
    property bool _welcomeBootChecked: false

    readonly property alias sidePanelRef: sidePanel
    readonly property alias wlogoutAppletRef: wlogoutApplet
    readonly property alias appLauncherRef: appLauncher
    readonly property alias configAppRef: configApp

    function reload(): string {
        if (lockscreenApplet.isLocked) {
            root._blockedReloadMode = "reload";
            console.warn("[Shell] No se puede recargar con la pantalla bloqueada.");
            return "No se puede recargar con la pantalla bloqueada, esperar.";
        }
        Quickshell.reload(false);
        return "OK";
    }

    function hardReload(): string {
        if (lockscreenApplet.isLocked) {
            root._blockedReloadMode = "hardReload";
            console.warn("[Shell] No se puede recargar con la pantalla bloqueada.");
            return "No se puede recargar con la pantalla bloqueada, esperar.";
        }
        Quickshell.reload(true);
        return "OK";
    }

    function notifyBlockedReload(mode: string): string {
        if (lockscreenApplet.isLocked) {
            root._blockedReloadMode = (mode && mode !== "") ? mode : "reload";
            return "queued";
        }
        return "unlocked";
    }

    Timer {
        id: welcomeAutoLaunchTimer
        interval: 500
        repeat: false
        onTriggered: {
            Quickshell.execDetached(["qs", "-p", ConfigIO.shellDir + "/modules/welcome/shell.qml"]);
        }
    }

    function _maybeLaunchWelcome() {
        if (root._welcomeBootChecked || !WelcomeConfig.ready) return;
        root._welcomeBootChecked = true;
        if (WelcomeConfig.showOnBoot && Quickshell.env("QS_DISABLE_WELCOME") !== "1") {
            welcomeAutoLaunchTimer.restart();
        }
    }

    Connections {
        target: WelcomeConfig
        function onReadyChanged() {
            root._maybeLaunchWelcome();
        }
    }

    Connections {
        target: NotificationStore
        function onTsLoadedChanged() {
            if (NotificationStore.tsLoaded) {
                UpdateState.triggerStartupCheckIfNeeded();
            }
        }
    }

    Component.onCompleted: {
        root._maybeLaunchWelcome();
        if (NotificationStore.tsLoaded) {
            UpdateState.triggerStartupCheckIfNeeded();
        }
    }

    Timer {
        id: blockedReloadNotifyTimer
        interval: 400
        repeat: false
        onTriggered: {
            if (lockscreenApplet.isLocked || root._blockedReloadMode === "") return;
            var mode = root._blockedReloadMode;
            root._blockedReloadMode = "";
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

    Component.onDestruction: {
        blockedReloadNotifyProc.running = false;
    }

    ShellIpcRouter {
        id: ipcRouter
        shellRoot: root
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


    // Registra el StatusNotifierWatcher en DBus desde el arranque sin instanciar SidePanel.
    readonly property int _trayBootCount: SystemTray.items.values ? SystemTray.items.values.length : 0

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

    DependencyDialog {
    }

    // Capa de wallpaper con parallax opcional en WlrLayer.Bottom.
    Background {
    }

    // Subcarpetas internas: Singletons/, Services/, ui/,
    // modules/ (bar, launcher, osd, polkit, overview, sidepanel, settings,
    // game_overlay, lockscreen, wlogout, background, shortcuts_viewer, slurp, welcome).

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

    // Askpass GUI para sudo — disparado por SUDO_ASKPASS=~/.config/quickshell/CripertoShell/modules/polkit/asksudo.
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
            if (isLocked) {
                OverlayManager.acquireBlocker("lockscreen", OverlayManager.tierSecurity);
                blockedReloadNotifyTimer.stop();
            } else {
                OverlayManager.releaseBlocker("lockscreen");
                if (root._blockedReloadMode !== "") {
                    blockedReloadNotifyTimer.restart();
                }
            }
        }
        onIsTestActiveChanged: {
            if (isTestActive) {
                OverlayManager.acquireBlocker("lockscreen-test", OverlayManager.tierSystem);
            } else {
                OverlayManager.releaseBlocker("lockscreen-test");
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

    // Selector de compartición de pantalla residente embebido — socket $XDG_RUNTIME_DIR/qs-share-picker.sock
    SharePickerApplet {
    }

    // Servicio en segundo plano para gestión de energía, inactividad e inhibidores
    readonly property var _powerManager: PowerManagementService

}
