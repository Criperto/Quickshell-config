// PowerManagementService.qml — Servicio reactivo central de inactividad, inhibición y energía.
// Gestiona IdleMonitor (Wayland ext-idle-notify-v1), detección de Fullscreen, MPRIS,
// conmutación automática de perfiles AC/Batería y atenuación con hyprsunset.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Services.Mpris
import CripertoShell 1.0

Singleton {
    id: root

    // Estado interno de seguimiento
    property bool _dimmed: false
    property bool _dpmsOff: false
    property bool _lowBatteryDimmed: false
    property bool _lowNotified: false
    property bool _criticalNotified: false
    property bool hasChargeLimitSupport: false

    // Inhibidores de Inactividad
    // 1. Detección reactiva de Pantalla Completa en cualquier monitor
    readonly property bool hasFullscreen: {
        if (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.hasFullscreen) return true;
        var mons = (Hyprland.monitors && Hyprland.monitors.values) ? Hyprland.monitors.values : [];
        for (var i = 0; i < mons.length; i++) {
            if (mons[i] && mons[i].activeWorkspace && mons[i].activeWorkspace.hasFullscreen) {
                return true;
            }
        }
        return false;
    }

    // 2. Detección de reproducción multimedia (MPRIS)
    readonly property bool isMediaPlaying: {
        if (typeof Mpris === "undefined" || !Mpris.players) return false;
        var list = Mpris.players.values || [];
        for (var i = 0; i < list.length; i++) {
            if (list[i] && list[i].playbackState === MprisPlaybackState.Playing) return true;
        }
        return false;
    }

    // 3. Estado de inhibición global consolidado
    readonly property bool isInhibited: {
        if (EnergyConfig.caffeineEnabled) return true;
        if (EnergyConfig.inhibitOnFullscreen && root.hasFullscreen) return true;
        if (EnergyConfig.inhibitOnMedia && root.isMediaPlaying) return true;
        return false;
    }

    // Temporizador de Modo Cafeína
    Timer {
        id: caffeineExpiryTimer
        interval: Math.max(1, EnergyConfig.caffeineTimer) * 60 * 1000
        repeat: false
        running: EnergyConfig.caffeineEnabled && EnergyConfig.caffeineTimer > 0
        onTriggered: {
            EnergyConfig.caffeineEnabled = false;
        }
    }

    // Monitores de Inactividad (ext-idle-notify-v1)

    // 1. Bloqueo de sesión
    IdleMonitor {
        id: lockIdleMonitor
        timeout: Math.max(5, EnergyConfig.lockTimeout * 60)
        enabled: EnergyConfig.lockEnabled && EnergyConfig.lockTimeout > 0 && !root.isInhibited
        respectInhibitors: true
        onIsIdleChanged: {
            if (isIdle) root.triggerLock();
        }
    }

    // 2. Atenuación de pantalla (hyprsunset gamma)
    IdleMonitor {
        id: dimIdleMonitor
        timeout: Math.max(5, EnergyConfig.dimTimeout * 60)
        enabled: EnergyConfig.dimEnabled && EnergyConfig.dimTimeout > 0 && !root.isInhibited
        respectInhibitors: true
        onIsIdleChanged: {
            if (isIdle) {
                root.triggerDim();
            } else {
                root.restoreDim();
            }
        }
    }

    // 3. Apagado de pantalla (DPMS)
    IdleMonitor {
        id: dpmsIdleMonitor
        timeout: Math.max(5, EnergyConfig.dpmsTimeout * 60)
        enabled: EnergyConfig.dpmsEnabled && EnergyConfig.dpmsTimeout > 0 && !EnergyConfig.directSuspend && !root.isInhibited
        respectInhibitors: true
        onIsIdleChanged: {
            if (isIdle) {
                root.triggerDpms();
            } else {
                root.restoreDpms();
            }
        }
    }

    // 4. Suspensión del equipo (systemctl suspend)
    IdleMonitor {
        id: sleepIdleMonitor
        timeout: Math.max(5, EnergyConfig.sleepTimeout * 60)
        enabled: EnergyConfig.sleepEnabled && EnergyConfig.sleepTimeout > 0 && !root.isInhibited
        respectInhibitors: true
        onIsIdleChanged: {
            if (isIdle) root.triggerSleep();
        }
    }

    // Disparadores y Acciones Seguras

    function triggerLock() {
        Quickshell.execDetached(["loginctl", "lock-session"]);
    }

    function triggerDim() {
        root._dimmed = true;
        var gammaPct = Math.max(10, Math.min(90, Math.round(EnergyConfig.dimGamma)));
        DisplaysState.applyTransientGamma(gammaPct);
    }

    function restoreDim() {
        if (!root._dimmed && !root._lowBatteryDimmed) return;
        root._dimmed = false;
        root._lowBatteryDimmed = false;
        DisplaysState.applySunsetLive();
    }

    function triggerDpms() {
        root._dpmsOff = true;
        Quickshell.execDetached(["hyprctl", "eval", "hl.dispatch(hl.dsp.dpms({ state = 'off' }))"]);
    }

    function restoreDpms() {
        root._dpmsOff = false;
        Quickshell.execDetached(["hyprctl", "eval", "hl.dispatch(hl.dsp.dpms({ state = 'on' }))"]);
        root.restoreDim();
    }

    function triggerSleep() {
        Quickshell.execDetached(["systemctl", "suspend"]);
    }

    // Restaurar inmediatamente si se activa el modo Cafeína o entra un inhibidor
    onIsInhibitedChanged: {
        if (root.isInhibited) {
            if (root._dimmed || root._lowBatteryDimmed) root.restoreDim();
            if (root._dpmsOff) root.restoreDpms();
        }
    }

    // Gestión Reactiva de Batería y Fuente AC
    Connections {
        target: BatteryState
        function onStateChanged() {
            root._evaluateBatteryPolicy();
        }
        function onPercentageChanged() {
            root._evaluateBatteryPolicy();
        }
    }

    function _evaluateBatteryPolicy() {
        if (!BatteryState.hasBattery) return;

        var s = BatteryState.state; // 1 = charging, 2 = discharging, 4 = full
        var pct = BatteryState.percentage;

        // Conectado a corriente (AC)
        if (s === 1 || s === 4) {
            root._lowNotified = false;
            root._criticalNotified = false;
            if (root._lowBatteryDimmed) {
                root.restoreDim();
            }
            if (CpuPowerService.available && EnergyConfig.autoSwitchProfiles && EnergyConfig.acProfile) {
                if (CpuPowerService.currentGovernor !== EnergyConfig.acProfile) {
                    CpuPowerService.setGovernor(EnergyConfig.acProfile);
                }
            }
            return;
        }

        // En batería (discharging)
        if (s === 2) {
            // 1. Umbral forzado de Power-Saver
            if (CpuPowerService.available && pct <= EnergyConfig.lowBatteryProfileThreshold) {
                if (CpuPowerService.currentGovernor !== "power-saver") {
                    CpuPowerService.setGovernor("power-saver");
                }
            } else if (CpuPowerService.available && EnergyConfig.autoSwitchProfiles && EnergyConfig.batteryProfile) {
                if (CpuPowerService.currentGovernor !== EnergyConfig.batteryProfile) {
                    CpuPowerService.setGovernor(EnergyConfig.batteryProfile);
                }
            }

            // 2. Atenuación por baja batería
            if (EnergyConfig.dimOnLowBattery && pct <= EnergyConfig.lowBatteryDimThreshold) {
                if (!root._lowBatteryDimmed && !root.isInhibited) {
                    root._lowBatteryDimmed = true;
                    var gammaPct = Math.max(10, Math.min(90, Math.round(EnergyConfig.dimGamma)));
                    DisplaysState.applyTransientGamma(gammaPct);
                }
            } else if (root._lowBatteryDimmed && pct > EnergyConfig.lowBatteryDimThreshold) {
                root.restoreDim();
            }

            // 3. Notificación de batería baja
            if (pct <= EnergyConfig.lowBatteryNotifyThreshold && !root._lowNotified) {
                root._lowNotified = true;
                Quickshell.execDetached([
                    "notify-send",
                    "-u", "normal",
                    "-a", I18n.t("common.system", "Sistema"),
                    "-i", "battery-caution",
                    I18n.t("config.energy.low_battery_threshold"),
                    Math.round(pct) + "% · " + I18n.t("config.energy.low_battery_notify_body", "Conectá el cargador para evitar suspensión.")
                ]);
            } else if (pct > EnergyConfig.lowBatteryNotifyThreshold + 5) {
                root._lowNotified = false;
            }

            // 4. Batería crítica y acción de emergencia
            if (pct <= EnergyConfig.criticalBatteryThreshold && !root._criticalNotified) {
                root._criticalNotified = true;
                Quickshell.execDetached([
                    "notify-send",
                    "-u", "critical",
                    "-a", I18n.t("common.system", "Sistema"),
                    "-i", "battery-caution",
                    I18n.t("config.energy.critical_battery_threshold"),
                    Math.round(pct) + "% · " + I18n.t("config.energy.critical_battery_notify_body", "Nivel crítico alcanzado.")
                ]);
                var act = EnergyConfig.criticalBatteryAction;
                if (act === "suspend") {
                    root.triggerSleep();
                } else if (act === "poweroff") {
                    Quickshell.execDetached(["systemctl", "poweroff"]);
                } else if (act === "hibernate") {
                    Quickshell.execDetached(["systemctl", "hibernate"]);
                }
            } else if (pct > EnergyConfig.criticalBatteryThreshold + 3) {
                root._criticalNotified = false;
            }
        }
    }

    // Inhibidor de botones físicos de energía/suspensión (handle-power-key:handle-suspend-key)
    // Mientras CripertoShell corre, systemd-logind ignora el botón físico para que Hyprland
    // abra wlogout con confirmación. Al salir o caer CripertoShell, el descriptor stdin se cierra
    // automáticamente y systemd-logind retoma el comportamiento directo por defecto.
    Process {
        id: hardwareKeyInhibitorProc
        stdinEnabled: true
        command: [
            "systemd-inhibit",
            "--what=handle-power-key:handle-suspend-key",
            "--who=CripertoShell",
            "--why=CripertoShell intercepts hardware power and sleep buttons",
            "--mode=block",
            "/bin/cat"
        ]
        running: true
        onExited: (code, status) => {
            if (code !== 0) {
                console.warn("[PowerManagementService] hardwareKeyInhibitorProc exited with code:", code);
            }
        }
    }

    // Soporte de Umbral de Carga en Sysfs (Laptops)
    property bool _chargeLimitReady: false

    Process {
        id: checkChargeLimitProc
        command: ["sh", "-c", "for f in /sys/class/power_supply/BAT*/charge_control_end_threshold; do [ -f \"$f\" ] && exit 0; done; exit 1"]
        running: false
        onExited: (code, status) => {
            root.hasChargeLimitSupport = (code === 0);
            root._chargeLimitReady = true;
        }
    }

    Timer {
        id: chargeLimitDebounceTimer
        interval: 600
        repeat: false
        onTriggered: root._execApplyChargeLimit()
    }

    function _execApplyChargeLimit() {
        if (!root.hasChargeLimitSupport) return;
        var limit = EnergyConfig.chargeLimitEnabled
            ? Math.max(60, Math.min(100, EnergyConfig.chargeLimitValue))
            : 100;
        var script = "for f in /sys/class/power_supply/BAT*/charge_control_end_threshold; do [ -f \"$f\" ] && echo " + limit + " > \"$f\"; done";
        Quickshell.execDetached(["pkexec", "sh", "-c", script]);
    }

    function applyChargeLimit() {
        if (!root._chargeLimitReady || !root.hasChargeLimitSupport) return;
        chargeLimitDebounceTimer.restart();
    }

    Connections {
        target: EnergyConfig
        function onChargeLimitEnabledChanged() { root.applyChargeLimit(); }
        function onChargeLimitValueChanged()   { root.applyChargeLimit(); }
    }

    Component.onCompleted: {
        checkChargeLimitProc.running = true;
        root._evaluateBatteryPolicy();
    }

    Component.onDestruction: {
        caffeineExpiryTimer.stop();
        chargeLimitDebounceTimer.stop();
        if (checkChargeLimitProc.running) checkChargeLimitProc.running = false;
        if (hardwareKeyInhibitorProc.running) hardwareKeyInhibitorProc.running = false;
    }
}
