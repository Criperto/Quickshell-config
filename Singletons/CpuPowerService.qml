pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0

Singleton {
    id: root

    // Perfil de energía actual ("power-saver", "balanced", "performance")
    property string currentProfile: "balanced"

    // Alias retrocompatible para componentes que leen currentGovernor
    readonly property alias currentGovernor: root.currentProfile

    // Perfiles disponibles detectados en la plataforma actual
    property var availableProfiles: ["power-saver", "balanced"]

    // Definición completa de modos soportados
    readonly property var allModes: [
        { key: "power-saver",  legacyKey: "powersave",   labelKey: "common.states.powersave",   icon: "power-saver.svg" },
        { key: "balanced",     legacyKey: "schedutil",   labelKey: "common.states.standard",    icon: "balance.svg"     },
        { key: "performance",  legacyKey: "performance", labelKey: "common.states.performance", icon: "rocket-launch.svg" }
    ]

    // Expone los modos soportados dinámicamente en este hardware
    readonly property var modes: {
        var list = []
        for (var i = 0; i < allModes.length; i++) {
            if (availableProfiles.indexOf(allModes[i].key) >= 0) {
                list.push(allModes[i])
            }
        }
        return list.length > 0 ? list : allModes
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
        for (var i = 0; i < allModes.length; i++) {
            if (allModes[i].key === norm || allModes[i].legacyKey === norm) return allModes[i]
        }
        return allModes[1]
    }

    property var _detectedProfiles: []

    // ── Leer perfil actual (vía powerprofilesctl get — sin sudo) ─────────────
    Process {
        id: getProfileProc
        command: ["powerprofilesctl", "get"]
        running: false
        stdout: SplitParser {
            onRead: (line) => {
                var t = line.trim()
                if (t !== "") root.currentProfile = root.normalizeKey(t)
            }
        }
    }

    // ── Listar perfiles disponibles en el sistema ────────────────────────────
    Process {
        id: listProfilesProc
        command: ["powerprofilesctl", "list"]
        running: false
        stdout: SplitParser {
            onRead: (line) => {
                var trimmed = line.trim()
                if (trimmed.endsWith(":")) {
                    var name = trimmed.slice(0, -1)
                    if (name.startsWith("* ")) name = name.slice(2).trim()
                    if (name === "power-saver" || name === "balanced" || name === "performance") {
                        if (root._detectedProfiles.indexOf(name) < 0) {
                            root._detectedProfiles.push(name)
                        }
                    }
                }
            }
        }
        onExited: (code, status) => {
            if (root._detectedProfiles.length > 0) {
                root.availableProfiles = root._detectedProfiles.slice()
            }
        }
    }

    // ── Aplicar perfil (vía powerprofilesctl set — Polkit nativo, sin sudo) ──
    Process {
        id: setProfileProc
        property string profileArg: ""
        command: ["powerprofilesctl", "set", profileArg]
        running: false
        onExited: (code, status) => {
            getProfileProc.running = true
        }
    }

    function setProfile(prof) {
        var norm = normalizeKey(prof)
        if (norm !== currentProfile) {
            setProfileProc.profileArg = norm
            setProfileProc.running = true
        }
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
