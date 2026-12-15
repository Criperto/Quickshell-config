pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0
import "BarLayoutLogic.js" as BarLogic

// LayoutPresetService.qml — Presets unificados de Barra + Dock en $XDG_CONFIG_HOME/cripertoshell/presets/layout/.
Singleton {
    id: root

    readonly property string presetsDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/cripertoshell/presets/layout"
    property var userPresets: []
    property bool busy: false
    signal presetsChanged()
    signal presetApplied(string name)

    readonly property var builtinPresets: [
        {
            id: "classic",
            name: "Criperto Classic",
            description: "Barra flotante superior clásica con dock macOS inferior.",
            bar: {
                barStyle: "floating",
                barPosition: "top",
                barHeight: 30,
                bgOpacity: 0.50,
                borderEnabled: false,
                workspaceStyle: "pill",
                osdMode: "workspaces_morph",
                barLayout: BarLogic.defaultLayout()
            },
            dock: {
                enabled: true,
                position: "bottom",
                dockStyle: "floating",
                alignment: "center",
                indicatorStyle: "dot",
                macosAnimation: true
            }
        },
        {
            id: "islands",
            name: "Islands Pro",
            description: "Barra en 3 islas flotantes independientes con ventana activa, clima y monitor de sistema.",
            bar: {
                barStyle: "islands",
                barPosition: "top",
                barHeight: 32,
                bgOpacity: 0.62,
                borderEnabled: true,
                borderColorMode: "ambient",
                specularHighlight: true,
                workspaceStyle: "pill",
                osdMode: "center_bar",
                barLayout: {
                    left: [
                        { id: "launcher_1", type: "launcher_btn" },
                        { id: "workspaces_1", type: "workspaces" },
                        { id: "active_window_1", type: "active_window" }
                    ],
                    center: [
                        { id: "clock_1", type: "clock" },
                        { id: "weather_1", type: "weather" }
                    ],
                    right: [
                        { id: "media_1", type: "media" },
                        { id: "sys_stats_1", type: "sys_stats" },
                        { id: "recording_1", type: "recording" },
                        { id: "status_cluster_1", type: "status_cluster" },
                        { id: "battery_1", type: "battery" },
                        { id: "privacy_1", type: "privacy" }
                    ]
                }
            },
            dock: {
                enabled: true,
                position: "bottom",
                dockStyle: "floating",
                alignment: "center",
                indicatorStyle: "pill",
                macosAnimation: true
            }
        },
        {
            id: "macos",
            name: "macOS Clean",
            description: "Barra superior compacta de borde a borde con bandeja inline y dock flotante.",
            bar: {
                barStyle: "bar",
                barPosition: "top",
                barHeight: 28,
                bgOpacity: 0.55,
                borderEnabled: false,
                workspaceStyle: "dot",
                osdMode: "center_bar",
                barLayout: {
                    left: [
                        { id: "launcher_1", type: "launcher_btn" },
                        { id: "active_window_1", type: "active_window" }
                    ],
                    center: [
                        { id: "workspaces_1", type: "workspaces" }
                    ],
                    right: [
                        { id: "media_1", type: "media" },
                        { id: "inline_tray_1", type: "inline_tray" },
                        { id: "status_cluster_1", type: "status_cluster" },
                        { id: "battery_1", type: "battery" },
                        { id: "clock_1", type: "clock" }
                    ]
                }
            },
            dock: {
                enabled: true,
                position: "bottom",
                dockStyle: "floating",
                alignment: "center",
                indicatorStyle: "dot",
                showLauncherButton: true,
                macosAnimation: true
            }
        },
        {
            id: "dynamic_island",
            name: "Dynamic Island",
            description: "Cápsula central morphing que unifica workspaces, multimedia, grabación y OSD.",
            bar: {
                barStyle: "dynamic-island",
                barPosition: "top",
                barHeight: 32,
                bgOpacity: 0.72,
                borderEnabled: true,
                borderColorMode: "ambient",
                specularHighlight: true,
                osdMode: "workspaces_morph",
                barLayout: {
                    left: [
                        { id: "launcher_1", type: "launcher_btn" },
                        { id: "weather_1", type: "weather" }
                    ],
                    center: [
                        { id: "dynamic_island_1", type: "dynamic_island" }
                    ],
                    right: [
                        { id: "status_cluster_1", type: "status_cluster" },
                        { id: "battery_1", type: "battery" },
                        { id: "clock_1", type: "clock" }
                    ]
                }
            },
            dock: {
                enabled: true,
                position: "bottom",
                dockStyle: "floating",
                alignment: "center",
                indicatorStyle: "glow",
                macosAnimation: true
            }
        },
        {
            id: "vertical",
            name: "Vertical Productivity",
            description: "Barra lateral izquierda vertical con reloj apilado, workspaces y dock inferior pegado.",
            bar: {
                barStyle: "floating",
                barPosition: "left",
                barHeight: 38,
                bgOpacity: 0.65,
                borderEnabled: true,
                borderColorMode: "ambient",
                workspaceStyle: "pill",
                osdMode: "unified_osd",
                barLayout: {
                    left: [
                        { id: "launcher_1", type: "launcher_btn" },
                        { id: "workspaces_1", type: "workspaces" }
                    ],
                    center: [
                        { id: "media_1", type: "media" },
                        { id: "sys_stats_1", type: "sys_stats" }
                    ],
                    right: [
                        { id: "recording_1", type: "recording" },
                        { id: "status_cluster_1", type: "status_cluster" },
                        { id: "battery_1", type: "battery" },
                        { id: "clock_1", type: "clock" },
                        { id: "privacy_1", type: "privacy" }
                    ]
                }
            },
            dock: {
                enabled: true,
                position: "bottom",
                dockStyle: "attached",
                alignment: "center",
                indicatorStyle: "underline",
                macosAnimation: true
            }
        }
    ]

    function captureCurrentSnapshot(name) {
        return {
            name: name || "Custom Preset",
            version: 1,
            bar: {
                barStyle: BarStyleConfig.barStyle,
                barPosition: BarStyleConfig.barPosition,
                barHeight: BarStyleConfig.barHeight,
                bgOpacity: BarStyleConfig.bgOpacity,
                floatingRadius: BarStyleConfig.floatingRadius,
                islandRadius: BarStyleConfig.islandRadius,
                floatingMargin: BarStyleConfig.floatingMargin,
                islandSpacing: BarStyleConfig.islandSpacing,
                islandUseBarOpacity: BarStyleConfig.islandUseBarOpacity,
                islandOpacity: BarStyleConfig.islandOpacity,
                borderEnabled: BarStyleConfig.borderEnabled,
                borderWidth: BarStyleConfig.borderWidth,
                borderColorMode: BarStyleConfig.borderColorMode,
                specularHighlight: BarStyleConfig.specularHighlight,
                workspaceStyle: BarStyleConfig.workspaceStyle,
                onlyOccupiedWorkspaces: BarStyleConfig.onlyOccupiedWorkspaces,
                osdMode: BarStyleConfig.osdMode,
                widgetSpacing: BarStyleConfig.widgetSpacing,
                barSidePadding: BarStyleConfig.barSidePadding,
                barLayout: BarStyleConfig.barLayout,
                widgetConfigs: BarStyleConfig.widgetConfigs
            },
            dock: {
                enabled: DockConfig.enabled,
                position: DockConfig.position,
                dockStyle: DockConfig.dockStyle,
                alignment: DockConfig.alignment,
                indicatorStyle: DockConfig.indicatorStyle,
                indicatorColorMode: DockConfig.indicatorColorMode,
                iconShape: DockConfig.iconShape,
                showLauncherButton: DockConfig.showLauncherButton,
                showUnpinnedApps: DockConfig.showUnpinnedApps,
                macosAnimation: DockConfig.macosAnimation,
                bgOpacity: DockConfig.bgOpacity,
                radius: DockConfig.radius
            }
        }
    }

    function applyPreset(presetOrId) {
        var obj = null
        if (typeof presetOrId === "string") {
            for (var i = 0; i < builtinPresets.length; i++) {
                if (builtinPresets[i].id === presetOrId) {
                    obj = builtinPresets[i]
                    break
                }
            }
            if (!obj) {
                loadUserPreset(presetOrId)
                return true
            }
        } else if (presetOrId && typeof presetOrId === "object") {
            obj = presetOrId
        }
        if (!obj) return false

        if (obj.bar && typeof obj.bar === "object") {
            var b = obj.bar
            var bKeys = ["barStyle", "barPosition", "barHeight", "bgOpacity", "floatingRadius", "floatingMargin",
                         "borderEnabled", "borderWidth", "borderColorMode", "specularHighlight", "workspaceStyle",
                         "onlyOccupiedWorkspaces", "osdMode", "widgetSpacing", "barSidePadding"]
            for (var bi = 0; bi < bKeys.length; bi++) {
                var bk = bKeys[bi]
                if (b[bk] !== undefined && BarStyleConfig[bk] !== b[bk]) {
                    BarStyleConfig[bk] = b[bk]
                }
            }
            if (b.barLayout !== undefined) {
                BarStyleConfig.barLayoutJson = JSON.stringify(BarLogic.normalizeLayout(b.barLayout, BarWidgetRegistry.validTypeMap()))
            }
            if (b.widgetConfigs !== undefined) {
                BarStyleConfig.widgetConfigsJson = JSON.stringify(BarLogic.normalizeWidgetConfigs(b.widgetConfigs))
            }
        }

        if (obj.dock && typeof obj.dock === "object") {
            var d = obj.dock
            var dKeys = ["enabled", "dockStyle", "alignment", "indicatorStyle", "indicatorColorMode",
                         "iconShape", "showLauncherButton", "showUnpinnedApps", "macosAnimation", "bgOpacity", "radius"]
            for (var di = 0; di < dKeys.length; di++) {
                var dk = dKeys[di]
                if (d[dk] !== undefined && DockConfig[dk] !== d[dk]) {
                    DockConfig[dk] = d[dk]
                }
            }
            if (d.position !== undefined && d.position !== BarStyleConfig.barPosition) {
                DockConfig.position = d.position
            }
        }

        presetApplied(obj.name || obj.id || "preset")
        return true
    }

    function _sanitizeName(name) {
        return String(name || "").trim().replace(/[^a-zA-Z0-9_\- ]/g, "_").replace(/\s+/g, "_")
    }

    function refreshUserPresets() {
        listProc.tempList = []
        listProc.command = [
            "/bin/sh", "-c",
            'mkdir -p "$1" && find "$1" -maxdepth 1 -name "*.json" -printf "%f\\n" | sort',
            "_", root.presetsDir
        ]
        listProc.running = false
        listProc.running = true
    }

    function saveCurrentAsPreset(name) {
        var clean = _sanitizeName(name)
        if (!clean) return false
        var payload = JSON.stringify(captureCurrentSnapshot(name.trim()), null, 2)
        var targetPath = root.presetsDir + "/" + clean + ".json"
        writeProc.command = [
            "/bin/sh", "-c",
            'mkdir -p "$1" && printf "%s" "$3" > "$2.tmp" && mv "$2.tmp" "$2"',
            "_", root.presetsDir, targetPath, payload
        ]
        writeProc.running = false
        writeProc.running = true
        return true
    }

    function loadUserPreset(cleanName) {
        var clean = _sanitizeName(cleanName.replace(/\.json$/i, ""))
        if (!clean) return
        var targetPath = root.presetsDir + "/" + clean + ".json"
        readProc.command = ["cat", targetPath]
        readProc.running = false
        readProc.running = true
    }

    function deleteUserPreset(cleanName) {
        var clean = _sanitizeName(cleanName.replace(/\.json$/i, ""))
        if (!clean) return
        var targetPath = root.presetsDir + "/" + clean + ".json"
        deleteProc.command = ["rm", "-f", "--", targetPath]
        deleteProc.running = false
        deleteProc.running = true
    }

    Process {
        id: listProc
        property var tempList: []
        running: false
        stdout: SplitParser {
            onRead: (line) => {
                var f = line.trim().replace(/\.json$/i, "")
                if (f) listProc.tempList.push(f)
            }
        }
        onExited: (code, status) => {
            root.userPresets = listProc.tempList.slice()
            listProc.tempList = []
        }
    }

    Process {
        id: writeProc
        running: false
        onExited: (code, status) => {
            if (code === 0) {
                root.refreshUserPresets()
                root.presetsChanged()
            }
        }
    }

    Process {
        id: readProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var txt = (text || "").trim()
                if (!txt) return
                try {
                    var obj = JSON.parse(txt)
                    root.applyPreset(obj)
                } catch (e) {
                    console.warn("[LayoutPresetService] Invalid preset JSON:", e.message)
                }
            }
        }
    }

    Process {
        id: deleteProc
        running: false
        onExited: (code, status) => {
            root.refreshUserPresets()
            root.presetsChanged()
        }
    }

    Component.onCompleted: refreshUserPresets()
    Component.onDestruction: {
        if (listProc.running) listProc.running = false
        if (writeProc.running) writeProc.running = false
        if (readProc.running) readProc.running = false
        if (deleteProc.running) deleteProc.running = false
    }
}
