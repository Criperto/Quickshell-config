// EnergyConfig.qml — Configuración persistente de Inactividad, Energía y Ahorro.
// Persistido en ~/.config/quickshell/config/energy.conf vía ConfigBinder.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

Singleton {
    id: root

    readonly property var schema: [
        { header: "Inactividad y Pantalla" },
        { key: "lockEnabled", type: "bool", default: true, label: "Bloquear sesión tras inactividad" },
        { key: "lockTimeout", type: "int", min: 1, max: 240, default: 15, suffix: " min", label: "Tiempo para bloquear sesión" },
        { key: "dimEnabled", type: "bool", default: false, label: "Atenuar pantalla tras inactividad" },
        { key: "dimTimeout", type: "int", min: 0, max: 120, default: 0, suffix: " min", label: "Tiempo para atenuar pantalla" },
        { key: "dimGamma", type: "int", min: 10, max: 80, default: 30, suffix: " %", label: "Nivel de atenuación gamma (hyprsunset)" },
        { key: "dpmsEnabled", type: "bool", default: false, label: "Apagar pantalla (DPMS)" },
        { key: "dpmsTimeout", type: "int", min: 0, max: 180, default: 0, suffix: " min", label: "Tiempo para apagar pantalla" },
        { key: "sleepEnabled", type: "bool", default: false, label: "Suspender equipo automáticamente" },
        { key: "sleepTimeout", type: "int", min: 0, max: 360, default: 0, suffix: " min", label: "Tiempo para suspender equipo" },
        { key: "directSuspend", type: "bool", default: false, label: "Suspender directo (sin apagar pantalla antes)" },

        { header: "Inhibidores y Modo Cafeína" },
        { key: "caffeineEnabled", type: "bool", default: false, label: "Modo Cafeína (Evitar reposo)" },
        { key: "caffeineTimer", type: "int", min: 0, max: 240, default: 0, suffix: " min", label: "Temporizador de Cafeína (0 = indefinido)" },
        { key: "inhibitOnMedia", type: "bool", default: true, label: "Inhibir con reproducción de música o video" },
        { key: "inhibitOnFullscreen", type: "bool", default: true, label: "Inhibir con aplicaciones en pantalla completa" },

        { header: "Perfiles de Rendimiento y Batería" },
        { key: "autoSwitchProfiles", type: "bool", default: true, label: "Cambiar perfil según fuente de alimentación" },
        { key: "acProfile", type: "string", default: "balanced", label: "Perfil al estar en corriente (AC)" },
        { key: "batteryProfile", type: "string", default: "power-saver", label: "Perfil al estar con batería" },
        { key: "lowBatteryProfileThreshold", type: "int", min: 5, max: 50, default: 20, suffix: " %", label: "Cambiar a ahorro forzado al llegar a" },
        { key: "dimOnLowBattery", type: "bool", default: false, label: "Atenuar pantalla en batería baja" },
        { key: "lowBatteryDimThreshold", type: "int", min: 5, max: 40, default: 20, suffix: " %", label: "Umbral de batería baja para atenuar" },
        { key: "lowBatteryNotifyThreshold", type: "int", min: 5, max: 40, default: 20, suffix: " %", label: "Notificar batería baja al llegar a" },
        { key: "criticalBatteryThreshold", type: "int", min: 2, max: 15, default: 5, suffix: " %", label: "Umbral de batería crítica" },
        { key: "criticalBatteryAction", type: "string", default: "suspend", label: "Acción en batería crítica" },
        { key: "chargeLimitEnabled", type: "bool", default: false, label: "Limitar carga de batería para cuidado de salud" },
        { key: "chargeLimitValue", type: "int", min: 60, max: 100, default: 80, suffix: " %", label: "Límite de carga máxima" }
    ]

    property bool lockEnabled: true
    property int lockTimeout: 15
    property bool dimEnabled: false
    property int dimTimeout: 0
    property int dimGamma: 30
    property bool dpmsEnabled: false
    property int dpmsTimeout: 0
    property bool sleepEnabled: false
    property int sleepTimeout: 0
    property bool directSuspend: false

    property bool caffeineEnabled: false
    property int caffeineTimer: 0
    property bool inhibitOnMedia: true
    property bool inhibitOnFullscreen: true

    property bool autoSwitchProfiles: true
    property string acProfile: "balanced"
    property string batteryProfile: "power-saver"
    property int lowBatteryProfileThreshold: 20
    property bool dimOnLowBattery: false
    property int lowBatteryDimThreshold: 20
    property int lowBatteryNotifyThreshold: 20
    property int criticalBatteryThreshold: 5
    property string criticalBatteryAction: "suspend"
    property bool chargeLimitEnabled: false
    property int chargeLimitValue: 80

    // ── Funciones de validación y encadenamiento seguro de tiempos ─────────────
    // Regla estricta: Dimming < DPMS < Suspend (o Dimming < Suspend si directSuspend)
    function setDimTimeout(val) {
        var v = Math.max(0, val);
        if (root.dimTimeout !== v) root.dimTimeout = v;
        if (root.dimEnabled && v > 0) {
            if (root.dpmsEnabled && root.dpmsTimeout > 0 && root.dpmsTimeout <= v) {
                root.dpmsTimeout = v + 1;
            }
            if (root.sleepEnabled && root.sleepTimeout > 0 && root.sleepTimeout <= v) {
                root.sleepTimeout = v + 1;
            }
        }
    }

    function setDpmsTimeout(val) {
        var minVal = (root.dimEnabled && root.dimTimeout > 0) ? (root.dimTimeout + 1) : 1;
        var v = Math.max(minVal, val);
        if (root.dpmsTimeout !== v) root.dpmsTimeout = v;
        if (root.sleepEnabled && root.sleepTimeout > 0 && !root.directSuspend && root.sleepTimeout <= v) {
            root.sleepTimeout = v + 1;
        }
    }

    function setSleepTimeout(val) {
        var minVal = 1;
        if (!root.directSuspend && root.dpmsEnabled && root.dpmsTimeout > 0) {
            minVal = root.dpmsTimeout + 1;
        } else if (root.dimEnabled && root.dimTimeout > 0) {
            minVal = root.dimTimeout + 1;
        }
        var v = Math.max(minVal, val);
        if (root.sleepTimeout !== v) root.sleepTimeout = v;
    }

    ConfigBinder {
        id: binder
        target: root
        configName: "energy"
    }
}
