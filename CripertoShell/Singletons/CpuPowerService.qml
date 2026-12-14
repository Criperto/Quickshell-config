pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

Singleton {
    id: root

    // Disponibilidad real de powerprofilesctl en el sistema
    property bool available: false

    // Perfil de energía actual ("power-saver", "balanced", "performance" o personalizado)
    property string currentProfile: "balanced"

    // Alias retrocompatible para componentes que leen currentGovernor
    readonly property alias currentGovernor: root.currentProfile

    // Perfiles disponibles detectados dinámicamente en el hardware actual
    property var availableProfiles: []

    // Definición de los 3 perfiles estándar reconocidos por el entorno
    readonly property var standardModes: [
        { key: "power-saver",  legacyKey: "powersave",   labelKey: "common.states.powersave",   icon: "power-saver.svg" },
        { key: "balanced",     legacyKey: "schedutil",   labelKey: "common.states.standard",    icon: "balance.svg"     },
        { key: "performance",  legacyKey: "performance", labelKey: "common.states.performance", icon: "rocket-launch.svg" }
    ]

    function _priority(k) {
        if (k === "power-saver" || k === "powersave") return 1
        if (k === "balanced" || k === "schedutil") return 2
        if (k === "performance") return 3
        return 10
    }

    function _formatCustomLabel(k) {
        if (!k) return ""
        var parts = k.replace(/[_-]+/g, " ").trim().split(" ")
        for (var i = 0; i < parts.length; i++) {
            if (parts[i].length > 0)
                parts[i] = parts[i].charAt(0).toUpperCase() + parts[i].slice(1)
        }
        return parts.join(" ")
    }

    // Expone dinámicamente solo los perfiles reales reportados por el daemon:
    // • Si es uno de los 3 estándar: usa su iconografía y traducciones nativas.
    // • Si no está disponible en la máquina: se oculta automáticamente.
    // • Si es un perfil extra no estándar: usa el ícono '?' (help.svg) y nombre capitalizado.
    readonly property var modes: {
        var list = []
        var profs = availableProfiles || []
        for (var i = 0; i < profs.length; i++) {
            var pKey = profs[i]
            var std = null
            for (var s = 0; s < standardModes.length; s++) {
                if (standardModes[s].key === pKey || standardModes[s].legacyKey === pKey) {
                    std = standardModes[s]
                    break
                }
            }
            if (std) {
                list.push({
                    key: std.key,
                    legacyKey: std.legacyKey,
                    labelKey: std.labelKey,
                    label: "",
                    icon: std.icon,
                    isCustom: false
                })
            } else {
                list.push({
                    key: pKey,
                    legacyKey: pKey,
                    labelKey: "",
                    label: root._formatCustomLabel(pKey),
                    icon: "help.svg",
                    isCustom: true
                })
            }
        }
        if (list.length > 0) return list
        if (!root.available) return []
        return [
            { key: "power-saver", legacyKey: "powersave", labelKey: "common.states.powersave", label: "", icon: "power-saver.svg", isCustom: false },
            { key: "balanced",    legacyKey: "schedutil", labelKey: "common.states.standard",  label: "", icon: "balance.svg",     isCustom: false }
        ]
    }

    function normalizeKey(k) {
        if (!k) return "balanced"
        if (k === "powersave" || k === "power-saver") return "power-saver"
        if (k === "schedutil" || k === "balanced") return "balanced"
        if (k === "performance") return "performance"
        return k
    }

    function modeForKey(k) {
        var norm = normalizeKey(k)
        for (var i = 0; i < modes.length; i++) {
            if (modes[i].key === norm || modes[i].legacyKey === norm) return modes[i]
        }
        return modes.length > 0 ? modes[0] : null
    }

    property var _detectedProfiles: []

    // Leer perfil actual (vía powerprofilesctl get — sin sudo)
    Process {
        id: getProfileProc
        property string _pendingProfile: ""
        command: ["/bin/sh", "-c", "exec powerprofilesctl get"]
        running: false
        onStarted: _pendingProfile = ""
        stdout: SplitParser {
            onRead: (line) => {
                var t = line.trim()
                if (t !== "") getProfileProc._pendingProfile = t
            }
        }
        onExited: (code, status) => {
            if (code === 0 && getProfileProc._pendingProfile !== "") {
                root.available = true
                root.currentProfile = root.normalizeKey(getProfileProc._pendingProfile)
            } else if (code === 127 || code === 126) {
                root.available = false
            } else if (code !== 0) {
                console.warn("[CpuPowerService] powerprofilesctl get falló, code:", code)
            }
        }
    }

    // Listar perfiles disponibles en el sistema
    Process {
        id: listProfilesProc
        command: ["/bin/sh", "-c", "exec powerprofilesctl list"]
        running: false
        onStarted: root._detectedProfiles = []
        stdout: SplitParser {
            onRead: (line) => {
                var trimmed = line.trim()
                if (trimmed.endsWith(":")) {
                    var name = trimmed.slice(0, -1)
                    if (name.startsWith("* ")) name = name.slice(2).trim()
                    if (name.length > 0 && name.indexOf(" ") === -1 && name.indexOf("\t") === -1) {
                        if (root._detectedProfiles.indexOf(name) < 0) {
                            root._detectedProfiles.push(name)
                        }
                    }
                }
            }
        }
        onExited: (code, status) => {
            if (code !== 0) {
                root._detectedProfiles = []
                root.available = false
                if (code === 127 || code === 126) {
                    root.availableProfiles = []
                } else {
                    console.warn("[CpuPowerService] powerprofilesctl list falló, code:", code)
                }
                return
            }
            if (root._detectedProfiles.length > 0) {
                var sorted = root._detectedProfiles.slice().sort((a, b) => root._priority(a) - root._priority(b))
                root.available = true
                root.availableProfiles = sorted
            } else {
                root.available = false
                root.availableProfiles = []
            }
        }
    }

    property string _queuedProfile: ""

    // Aplicar perfil (vía powerprofilesctl set — Polkit nativo, sin sudo)
    Process {
        id: setProfileProc
        property string profileArg: ""
        command: ["/bin/sh", "-c", "exec powerprofilesctl set \"$1\"", "_", profileArg]
        running: false
        onExited: (code, status) => {
            if (code === 127 || code === 126) {
                root._queuedProfile = ""
                root.available = false
                if (typeof DependencyService !== "undefined")
                    DependencyService.reportMissing("powerprofilesctl", "Power Profiles")
                return
            }
            if (code !== 0) {
                console.warn("[CpuPowerService] powerprofilesctl set falló, code:", code)
            }
            if (root._queuedProfile !== "" && root._queuedProfile !== setProfileProc.profileArg) {
                var next = root._queuedProfile
                root._queuedProfile = ""
                setProfileProc.profileArg = next
                setProfileProc.running = true
                return
            }
            root._queuedProfile = ""
            getProfileProc.running = true
        }
    }

    function setProfile(prof) {
        var norm = normalizeKey(prof)
        if (!root.available) return
        if (norm === currentProfile && !setProfileProc.running) return
        if (typeof DependencyService !== "undefined" && !DependencyService.require("powerprofilesctl", "Power Profiles"))
            return
        if (setProfileProc.running) {
            root._queuedProfile = norm
            return
        }
        root._queuedProfile = ""
        setProfileProc.profileArg = norm
        setProfileProc.running = true
    }

    function setGovernor(gov) {
        setProfile(gov)
    }

    function refresh() {
        root._detectedProfiles = []
        listProfilesProc.running = true
        getProfileProc.running = true
    }

    Component.onCompleted: {
        refresh()
    }

    Component.onDestruction: {
        if (getProfileProc.running) getProfileProc.running = false
        if (listProfilesProc.running) listProfilesProc.running = false
        if (setProfileProc.running) setProfileProc.running = false
    }
}
