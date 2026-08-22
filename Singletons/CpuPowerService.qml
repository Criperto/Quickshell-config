pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0
Singleton {
    id: root

    property string currentGovernor: "schedutil"

    readonly property var modes: [
        { key: "powersave",   labelKey: "common.states.powersave",   icon: "power-saver.svg" },
        { key: "schedutil",   labelKey: "common.states.standard",    icon: "balance.svg"     },
        { key: "performance", labelKey: "common.states.performance", icon: "rocket-launch.svg" }
    ]

    function modeForKey(k) {
        for (var i = 0; i < modes.length; i++)
            if (modes[i].key === k) return modes[i]
        return modes[1]
    }

    // ── Leer governor actual (lectura directa de sysfs, no necesita sudo) ─────
    Process {
        id: getGovernorProc
        command: ["cat", "/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor"]
        running: false
        stdout: SplitParser {
            onRead: (line) => {
                var t = line.trim()
                if (t !== "") root.currentGovernor = t
            }
        }
    }

    // ── Aplicar governor (usa sudo -A para pedir contraseña si es necesario) ─
    Process {
        id: setGovernorProc
        property string governorArg: ""
        command: ["sudo", "-A", "cpupower", "frequency-set", "-g", governorArg]
        running: false
        onExited: getGovernorProc.running = true
    }

    Component.onCompleted: {
        getGovernorProc.running = true
    }

    function setGovernor(gov) {
        if (gov !== currentGovernor) {
            setGovernorProc.governorArg = gov
            setGovernorProc.running = true
        }
    }

    Component.onDestruction: {
        if (getGovernorProc.running) getGovernorProc.running = false
        if (setGovernorProc.running) setGovernorProc.running = false
    }
}
