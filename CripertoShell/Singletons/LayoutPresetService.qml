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
    readonly property bool busy: pickerProc.running || transferReadProc.running || exportWriteProc.running
    property bool _destroying: false
    signal presetsChanged()
    signal presetApplied(string name)
    signal presetExported(string path)
    signal presetImported(string name)
    signal presetTransferError(string message)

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
                showLauncherButton: false,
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
                showLauncherButton: false,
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
                showLauncherButton: false,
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
                        { id: "workspaces_1", type: "workspaces" }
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
                showLauncherButton: false,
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
                showLauncherButton: false,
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
                showLauncherButton: Boolean(DockConfig.showLauncherButton),
                showUnpinnedApps: DockConfig.showUnpinnedApps,
                macosAnimation: DockConfig.macosAnimation,
                bgOpacity: DockConfig.bgOpacity,
                radius: DockConfig.radius,
                notificationBadgeStyle: DockConfig["notificationBadgeStyle"],
                notificationBadgeColorMode: DockConfig["notificationBadgeColorMode"],
                notificationBadgeRadius: DockConfig["notificationBadgeRadius"]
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
            var bKeys = ["barStyle", "barPosition", "barHeight", "bgOpacity", "floatingRadius", "islandRadius",
                         "floatingMargin", "islandSpacing", "islandUseBarOpacity", "islandOpacity",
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
                         "iconShape", "showLauncherButton", "showUnpinnedApps", "macosAnimation", "bgOpacity", "radius",
                         "notificationBadgeStyle", "notificationBadgeColorMode", "notificationBadgeRadius"]
            for (var di = 0; di < dKeys.length; di++) {
                var dk = dKeys[di]
                if (d[dk] !== undefined && DockConfig[dk] !== undefined && DockConfig[dk] !== d[dk]) {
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

    function _isBuiltinId(id) {
        for (var i = 0; i < builtinPresets.length; i++) {
            if (builtinPresets[i].id === id) return true
        }
        return false
    }

    function _atomicWriteCommand(targetPath, payload) {
        return [
            "/bin/sh", "-c",
            'dir=$(dirname "$1") && mkdir -p "$dir" && printf "%s" "$2" > "$1.tmp" && mv "$1.tmp" "$1"',
            "_", targetPath, payload
        ]
    }

    function _startBarrierProcess(proc) {
        proc.finalized = false
        proc.exited = false
        proc.exitCode = -1
        proc.streamDone = false
        proc.collectedText = ""
        proc.running = false
        proc.running = true
    }

    function _writePresetJson(cleanName, obj, importedDisplayName) {
        var clean = _sanitizeName(cleanName)
        if (!clean || !obj || typeof obj !== "object") return false
        var payload = ""
        try {
            payload = JSON.stringify(obj, null, 2)
        } catch (e) {
            return false
        }
        var targetPath = root.presetsDir + "/" + clean + ".json"
        writeProc.pendingMode = importedDisplayName ? "import" : "save"
        writeProc.pendingDisplayName = importedDisplayName || ""
        writeProc.command = _atomicWriteCommand(targetPath, payload)
        writeProc.running = false
        writeProc.running = true
        return true
    }

    function _openExportPicker(obj, nameHint) {
        var payload = ""
        try {
            payload = JSON.stringify(obj, null, 2)
        } catch (e) {
            presetTransferError(I18n.t("config.presets.export_serialize_error", "No se pudo serializar el preset."))
            return false
        }
        var base = _sanitizeName(String(nameHint || "").replace(/\.json$/i, "")) || "layout_preset"
        var defaultFileName = base + ".json"
        pickerProc.mode = "export"
        pickerProc.pendingExportJson = payload
        pickerProc.command = [
            ConfigIO.qsHelperBin, "file-picker", "--save",
            "--title", I18n.t("config.presets.export_title", "Exportar preset de layout"),
            "--accept-label", I18n.t("config.presets.export_accept", "Exportar"),
            "--current-name", defaultFileName,
            "--filter", I18n.t("config.presets.json_filter", "Presets JSON") + ":*.json"
        ]
        _startBarrierProcess(pickerProc)
        return true
    }

    function _saveImportedPreset(obj, filePath) {
        var p = String(filePath || "")
        var slash = p.lastIndexOf("/")
        var fileBase = (slash >= 0 ? p.slice(slash + 1) : p).replace(/\.json$/i, "")
        var rawName = (obj.name && String(obj.name).trim() !== "") ? String(obj.name).trim() : fileBase
        var sanitizedRaw = _sanitizeName(rawName.replace(/\.json$/i, ""))
        var clean = sanitizedRaw || _sanitizeName(fileBase) || "imported_preset"
        var existing = Array.isArray(root.userPresets) ? root.userPresets : []
        var collided = (existing.indexOf(clean) !== -1) || _isBuiltinId(clean)
        if (collided) {
            var base = _isBuiltinId(clean) ? (clean + "_custom") : clean
            var candidate = base
            var suffix = 2
            while (existing.indexOf(candidate) !== -1 || _isBuiltinId(candidate)) {
                candidate = base + "_" + suffix
                suffix++
            }
            clean = candidate
        }
        var savedObj = BarLogic.cloneObj(obj)
        if (savedObj.id !== undefined) delete savedObj.id
        var displayName = collided ? clean : (rawName || clean)
        savedObj.name = displayName
        if (!_writePresetJson(clean, savedObj, displayName)) {
            presetTransferError(I18n.t("config.presets.import_write_error", "No se pudo guardar el preset importado."))
            return false
        }
        return true
    }

    function exportPresetWithPicker(presetOrId) {
        if (pickerProc.running || transferReadProc.running || exportWriteProc.running) return false
        if (!presetOrId || presetOrId === "__current__") {
            return _openExportPicker(captureCurrentSnapshot("Criperto Layout"), "criperto-layout")
        }
        if (typeof presetOrId === "string") {
            for (var i = 0; i < builtinPresets.length; i++) {
                if (builtinPresets[i].id === presetOrId) {
                    return _openExportPicker(builtinPresets[i], builtinPresets[i].id || builtinPresets[i].name)
                }
            }
            var clean = _sanitizeName(presetOrId.replace(/\.json$/i, ""))
            if (!clean) {
                presetTransferError(I18n.t("config.presets.export_not_found", "No se encontró el preset a exportar."))
                return false
            }
            transferReadProc.startRead(root.presetsDir + "/" + clean + ".json", "export", clean)
            return true
        }
        if (typeof presetOrId === "object") {
            return _openExportPicker(presetOrId, presetOrId.name || presetOrId.id || "layout_preset")
        }
        return false
    }

    function importPresetWithPicker() {
        if (pickerProc.running || transferReadProc.running || exportWriteProc.running) return false
        pickerProc.mode = "import"
        pickerProc.pendingExportJson = ""
        pickerProc.command = [
            ConfigIO.qsHelperBin, "file-picker",
            "--title", I18n.t("config.presets.import_title", "Importar preset de layout"),
            "--accept-label", I18n.t("config.presets.import_accept", "Importar"),
            "--filter", I18n.t("config.presets.json_filter", "Presets JSON") + ":*.json"
        ]
        _startBarrierProcess(pickerProc)
        return true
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
        return _writePresetJson(clean, captureCurrentSnapshot(String(name).trim()), "")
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
        property string pendingMode: ""
        property string pendingDisplayName: ""
        running: false
        onExited: (code, status) => {
            if (root._destroying) return
            var mode = writeProc.pendingMode
            var dispName = writeProc.pendingDisplayName
            writeProc.pendingMode = ""
            writeProc.pendingDisplayName = ""
            if (code === 0) {
                root.refreshUserPresets()
                root.presetsChanged()
                if (mode === "import") {
                    root.presetImported(dispName)
                }
            } else if (mode === "import") {
                root.presetTransferError(I18n.t("config.presets.import_write_error", "No se pudo guardar el preset importado."))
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

    Process {
        id: pickerProc
        property string mode: ""
        property string pendingExportJson: ""
        property bool finalized: false
        property bool exited: false
        property int exitCode: -1
        property bool streamDone: false
        property string collectedText: ""
        running: false

        function _finalize() {
            if (root._destroying || pickerProc.finalized) return
            pickerProc.finalized = true
            var m = pickerProc.mode
            var payload = pickerProc.pendingExportJson
            var code = pickerProc.exitCode
            var raw = String(pickerProc.collectedText || "").trim()
            pickerProc.mode = ""
            pickerProc.pendingExportJson = ""
            if (code !== 0) {
                root.presetTransferError(I18n.t("config.presets.picker_error", "No se pudo abrir el selector de archivos."))
                return
            }
            var lines = raw !== "" ? raw.split(/\r?\n/) : []
            var selectedPath = lines.length > 0 ? lines[0].trim() : ""
            if (!selectedPath || selectedPath === "undefined") return
            if (m === "export") {
                if (!/\.json$/i.test(selectedPath)) {
                    selectedPath += ".json"
                }
                exportWriteProc.targetPath = selectedPath
                exportWriteProc.command = root._atomicWriteCommand(selectedPath, payload)
                exportWriteProc.running = false
                exportWriteProc.running = true
            } else if (m === "import") {
                transferReadProc.startRead(selectedPath, "import", selectedPath)
            }
        }

        stdout: StdioCollector {
            onStreamFinished: {
                pickerProc.collectedText = text || ""
                pickerProc.streamDone = true
                if (pickerProc.exited) pickerProc._finalize()
            }
        }
        onExited: (code, status) => {
            pickerProc.exitCode = code
            pickerProc.exited = true
            if (code !== 0 || pickerProc.streamDone) pickerProc._finalize()
        }
    }

    Process {
        id: transferReadProc
        property string mode: ""
        property string sourceLabel: ""
        property bool finalized: false
        property bool exited: false
        property int exitCode: -1
        property bool streamDone: false
        property string collectedText: ""
        running: false

        function startRead(filePath, transferMode, label) {
            transferReadProc.mode = transferMode
            transferReadProc.sourceLabel = label || ""
            transferReadProc.command = ["cat", filePath]
            root._startBarrierProcess(transferReadProc)
        }

        function _finalize() {
            if (root._destroying || transferReadProc.finalized) return
            transferReadProc.finalized = true
            var m = transferReadProc.mode
            var label = transferReadProc.sourceLabel
            var code = transferReadProc.exitCode
            var txt = String(transferReadProc.collectedText || "").trim()
            transferReadProc.mode = ""
            transferReadProc.sourceLabel = ""

            if (code !== 0) {
                root.presetTransferError(
                    m === "export"
                        ? I18n.t("config.presets.export_read_error", "No se pudo leer el preset seleccionado.")
                        : I18n.t("config.presets.import_read_error", "No se pudo leer el archivo seleccionado.")
                )
                return
            }
            if (!txt) {
                root.presetTransferError(I18n.t("config.presets.import_invalid", "El archivo no es un preset de layout JSON válido."))
                return
            }
            var obj = null
            try {
                obj = JSON.parse(txt)
            } catch (e) {
                root.presetTransferError(I18n.t("config.presets.import_invalid", "El archivo no es un preset de layout JSON válido."))
                return
            }
            var validBar = obj && obj.bar && typeof obj.bar === "object" && !Array.isArray(obj.bar)
            var validDock = obj && obj.dock && typeof obj.dock === "object" && !Array.isArray(obj.dock)
            if (!obj || typeof obj !== "object" || Array.isArray(obj) || (!validBar && !validDock)) {
                root.presetTransferError(I18n.t("config.presets.import_invalid", "El archivo no es un preset de layout JSON válido."))
                return
            }
            if (m === "export") {
                var nameHint = (obj.name && String(obj.name).trim() !== "") ? String(obj.name).trim() : label
                root._openExportPicker(obj, nameHint)
            } else if (m === "import") {
                root._saveImportedPreset(obj, label)
            }
        }

        stdout: StdioCollector {
            onStreamFinished: {
                transferReadProc.collectedText = text || ""
                transferReadProc.streamDone = true
                if (transferReadProc.exited) transferReadProc._finalize()
            }
        }
        onExited: (code, status) => {
            transferReadProc.exitCode = code
            transferReadProc.exited = true
            if (code !== 0 || transferReadProc.streamDone) transferReadProc._finalize()
        }
    }

    Process {
        id: exportWriteProc
        property string targetPath: ""
        running: false
        onExited: (code, status) => {
            if (root._destroying) return
            var path = exportWriteProc.targetPath
            exportWriteProc.targetPath = ""
            if (code === 0 && path !== "") {
                root.presetExported(path)
            } else {
                root.presetTransferError(I18n.t("config.presets.export_write_error", "No se pudo guardar el archivo exportado."))
            }
        }
    }

    Component.onCompleted: refreshUserPresets()
    Component.onDestruction: {
        root._destroying = true
        if (listProc.running) listProc.running = false
        if (writeProc.running) writeProc.running = false
        if (readProc.running) readProc.running = false
        if (deleteProc.running) deleteProc.running = false
        if (pickerProc.running) pickerProc.running = false
        if (transferReadProc.running) transferReadProc.running = false
        if (exportWriteProc.running) exportWriteProc.running = false
    }
}
