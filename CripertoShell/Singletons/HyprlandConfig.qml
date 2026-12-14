// HyprlandConfig.qml — Singleton de configuración para Hyprland.
//
// Se encarga de:
//   1. Exponer la configuración del compositor bajo el esquema declarativo (HyprlandSchema.js).
//   2. Leer defaults desde ~/.config/hypr/defaults/*.lua y overrides desde local/*.local.lua
//      mediante `qs-helper hypr-config read` (con coalescing de arranque en 30ms).
//   3. Persistir cambios mediante `qs-helper hypr-config patch` (sparse-by-construction).
//   4. Aplicar tweaks escalares en vivo vía `hyprctl eval 'hl.config({...})'` y reservar
//      `hyprctl reload config-only` para resets o cambios estructurales.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0
import "LuaConfigParser.js" as LuaParser
import "HyprlandSchema.js" as HyprlandSchema

Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME") ?? ""
    readonly property string xdgConfigHome: Quickshell.env("XDG_CONFIG_HOME") || (homeDir + "/.config")
    readonly property string hyprDir: xdgConfigHome + "/hypr"
    readonly property string hyprLocalDir: hyprDir + "/local"
    readonly property string qsHelperBin: Quickshell.shellDir + "/bin/qs-helper"

    property var _baseDefaults: ({})
    property string _lastEffectiveSnapshot: ""
    property var _dirtyFields: ({})
    property bool _forceReloadOnNextWrite: false
    property bool _loading: false

    // Encabezados de sección reactivos a I18n
    readonly property var _sectionHeaders: {
        var out = {}
        var headers = HyprlandSchema.SECTION_HEADERS
        var keys = Object.keys(headers)
        for (var i = 0; i < keys.length; i++) {
            var k = keys[i]
            var h = headers[k]
            out[k] = h.fallback !== undefined ? I18n.t(h.key, h.fallback) : I18n.t(h.key)
        }
        return out
    }

    // Schemas por sección generados declarativamente desde HyprlandSchema.FIELDS
    readonly property var sectionSchemas: {
        var secs = {}
        for (var i = 0; i < HyprlandSchema.SECTION_ORDER.length; i++) {
            secs[HyprlandSchema.SECTION_ORDER[i]] = []
        }
        var fields = HyprlandSchema.FIELDS
        for (var j = 0; j < fields.length; j++) {
            var f = fields[j]
            var item = {
                key: f.key,
                type: f.type,
                default: f.default,
                label: f.labelKey ? (f.labelFallback !== undefined ? I18n.t(f.labelKey, f.labelFallback) : I18n.t(f.labelKey)) : (f.labelFallback ?? ""),
                comment: f.commentKey ? (f.commentFallback !== undefined ? I18n.t(f.commentKey, f.commentFallback) : I18n.t(f.commentKey)) : (f.commentFallback ?? "")
            }
            if (f.min !== undefined) item.min = f.min
            if (f.max !== undefined) item.max = f.max
            if (f.showIf !== undefined) item.showIf = f.showIf
            if (f.widget !== undefined) item.widget = f.widget
            if (f.alpha !== undefined) item.alpha = f.alpha
            if (f.filter !== undefined) item.filter = f.filter
            if (f.values !== undefined) item.values = f.values
            if (f.subheaderKey) {
                item.subheader = f.subheaderFallback !== undefined
                    ? I18n.t(f.subheaderKey, f.subheaderFallback)
                    : I18n.t(f.subheaderKey)
            }
            if (f.labelItems !== undefined) {
                var lbls = []
                for (var l = 0; l < f.labelItems.length; l++) {
                    var li = f.labelItems[l]
                    lbls.push(li.key ? (li.fallback !== undefined ? I18n.t(li.key, li.fallback) : I18n.t(li.key)) : (li.fallback ?? ""))
                }
                item.labels = lbls
            }
            if (secs[f.section]) secs[f.section].push(item)
        }
        return secs
    }

    // Schema unificado para compatibilidad con lectores globales y reset completo
    readonly property var schema: {
        var schemas = root.sectionSchemas
        if (!schemas) return []
        var order = HyprlandSchema.SECTION_ORDER
        var combined = []
        for (var i = 0; i < order.length; i++) {
            var secKey = order[i]
            var items = schemas[secKey] || []
            for (var j = 0; j < items.length; j++) {
                if (j === 0) {
                    var copy = Object.assign({}, items[0])
                    copy.header = root._sectionHeaders[secKey]
                    combined.push(copy)
                } else {
                    combined.push(items[j])
                }
            }
        }
        return combined
    }

    // Propiedades reactivas: General
    property int borderSize: 0
    property int gapsIn: 3
    property int gapsOut: 10
    property int gapsWorkspaces: 50
    property bool resizeOnBorder: true
    property int extendBorderGrabArea: 15
    property bool hoverIconOnBorder: false
    property bool allowTearing: true
    property bool noFocusFallback: false
    property bool snapEnabled: false
    property int snapWindowGap: 10
    property int snapMonitorGap: 10
    property bool snapBorderOverlap: false
    property bool snapRespectGaps: false

    // Propiedades reactivas: Decoración y Opacidad
    property int rounding: 20
    property real roundingPower: 2.0
    property real activeOpacity: 1.0
    property real inactiveOpacity: 1.0
    property real fullscreenOpacity: 1.0
    property bool dimInactive: false
    property real dimStrength: 0.5
    property real dimSpecial: 0.2
    property real dimAround: 0.4
    property bool dimModal: true
    property bool borderPartOfWindow: true
    property string screenShader: ""

    // Propiedades reactivas: Sombras
    property bool shadowEnabled: false
    property int shadowRange: 2
    property int shadowRenderPower: 2
    property real shadowScale: 1.0
    property bool shadowSharp: false
    property string shadowColor: "#ee1a1a1a"

    // Propiedades reactivas: Desenfoque (Blur y Variantes)
    property bool blurEnabled: true
    property real quickshellBlurMax: 48.0
    property string blurVariant: "kawase"
    property bool blurProportional: false
    property int blurSize: 3
    property int blurPasses: 3
    property real blurNoise: 0.012
    property real blurContrast: 1.096
    property real blurBrightness: 1.0
    property real blurVibrancy: 0.2
    property real blurVibrancyDarkness: 0.2
    property bool blurIgnoreOpacity: true
    property bool blurNewOptimizations: true
    property bool blurXray: false
    property bool blurSpecial: true
    property bool blurPopups: true
    property real blurPopupsIgnorealpha: 0.2
    property bool blurInputMethods: false
    property real blurInputMethodsIgnorealpha: 0.2

    // Aliases para compatibilidad con código existente
    property alias ignore_opacity: root.blurIgnoreOpacity
    property alias new_optimizations: root.blurNewOptimizations
    property alias xray: root.blurXray
    property alias noise: root.blurNoise
    property alias contrast: root.blurContrast
    property alias brightness: root.blurBrightness
    property alias vibrancy: root.blurVibrancy
    property alias vibrancy_darkness: root.blurVibrancyDarkness
    property alias special: root.blurSpecial
    property alias popups: root.blurPopups
    property alias popups_ignorealpha: root.blurPopupsIgnorealpha
    property alias input_methods: root.blurInputMethods
    property alias input_methods_ignorealpha: root.blurInputMethodsIgnorealpha

    // Glass & Sub-variantes
    property int blurGlassSize: 44
    property real blurGlassRefraction: 3.7
    property real blurGlassRoughness: 0.23
    property real blurDropsSpeed: 3.0
    property real blurHeatShimmerSpeed: 1.0

    // Acrylic
    property real blurAcrylicRefraction: 22.0
    property int blurAcrylicBulb: 52
    property real blurAcrylicClarity: 0.82
    property real blurAcrylicAberration: 0.045
    property string blurAcrylicTint: "#1f000000"

    // Aurora
    property real blurAuroraSpeed: 1.0
    property real blurAuroraIntensity: 0.35
    property string blurAuroraColor1: "#29f0a0ff"
    property string blurAuroraColor2: "#7a4dffff"

    // Haze
    property real blurHazeIntensity: 0.12
    property real blurHazeIridescence: 0.14

    // Ripple
    property real blurRippleStrength: 30.0
    property int blurRippleRadius: 400
    property int blurRippleWidth: 32
    property real blurRippleDuration: 0.45

    // Water
    property real blurWaterStrength: 32.0
    property int blurWaterRadius: 20
    property real blurWaterSpeed: 0.76
    property real blurWaterDamping: 0.95
    property real blurWaterDuration: 12.0

    // Fluid Jar
    property string blurFluidJarColor: "#cc3399ff"
    property real blurFluidJarSpeed: 3.7
    property real blurFluidJarFillAmount: 0.5
    property real blurFluidJarMass: 1.4
    property real blurFluidJarPrecision: 2.0
    property real blurFluidJarTurbulence: 1.2
    property real blurFluidJarDistortion: 8.0

    // Propiedades reactivas: Efectos de Ventana
    property bool wobbleEnabled: false
    property int wobbleMesh: 20
    property int wobbleStiffness: 400
    property int wobbleDamping: 12
    property real wobbleMass: 1.0
    property real wobbleIntensity: 0.5

    property bool glowEnabled: false
    property int glowRange: 100
    property int glowRenderPower: 4
    property string glowColor: "#40ff0000"
    property string glowColorInactive: "#18ffffff"

    property bool motionBlurEnabled: false
    property int motionBlurSamples: 7

    // Propiedades reactivas: Animaciones
    property bool animationsEnabled: true
    property bool animationsWorkspaceWraparound: false

    // Propiedades reactivas: Layouts
    property string layout: "dwindle"
    property bool preserveSplit: true
    property bool smartSplit: false
    property int dwindleForceSplit: 0
    property real dwindleDefaultSplitRatio: 1.0
    property bool dwindleSmartResizing: true
    property bool dwindlePreciseMouseMove: false

    property string masterOrientation: "left"
    property real masterMfact: 0.55
    property string masterNewStatus: "master"
    property bool masterNewOnTop: false
    property bool masterSmartResizing: true
    property bool masterDropAtCursor: true

    property real scrollingColumnWidth: 0.5
    property string scrollingDirection: "right"
    property string scrollingFocusFitMethod: "center"
    property bool scrollingFollowFocus: true
    property bool scrollingWrapFocus: true

    // Propiedades reactivas: Teclado y Ratón
    property string kbLayout: "us,es"
    property string kbOptions: "grp:win_space_toggle"
    property int repeatRate: 25
    property int repeatDelay: 600
    property bool numlockByDefault: false
    property real sensitivity: 0.0
    property string accelProfile: "flat"
    property bool forceNoAccel: true
    property real scrollFactor: 1.0
    property bool leftHanded: false
    property int followMouse: 1
    property int followMouseShrink: 0
    property bool mouseRefocus: false
    property bool swallowFocusClick: false
    property int focusOnClose: 0
    property bool specialFallthrough: false

    // Propiedades reactivas: Touchpad, Tablet y Táctil
    property bool naturalScroll: false
    property bool tapToClick: true
    property bool disableWhileTyping: true
    property bool touchpadClickfinger: false
    property bool touchpadTapAndDrag: true
    property bool touchpadMiddleButtonEmulation: false
    property int touchpadDrag3fg: 0
    property bool touchpadDragLock: false
    property real touchpadScrollFactor: 1.0

    property bool tabletEnabled: false
    property bool tabletRelativeInput: false
    property bool tabletLeftHanded: false
    property bool touchdeviceEnabled: true

    // Propiedades reactivas: Gestos
    property bool workspaceSwipe: true
    property int workspaceSwipeDistance: 300
    property bool workspaceSwipeInvert: true
    property bool workspaceSwipeCreateNew: true
    property bool workspaceSwipeForever: false
    property real workspaceSwipeCancelRatio: 0.5
    property int workspaceSwipeMinSpeed: 20
    property bool workspaceSwipeDirectionLock: true
    property bool workspaceSwipeUseR: false

    // Propiedades reactivas: Cursor y Zoom
    property bool cursorEnableHyprcursor: true
    property bool cursorSyncGsettingsTheme: true
    property int cursorNoHardwareCursors: 1
    property int cursorInactiveTimeout: 0
    property bool cursorHideOnKeyPress: false
    property bool cursorHideOnTouch: true
    property bool cursorHideOnTablet: false
    property bool cursorNoWarps: false
    property int cursorWarpOnMonitorChange: -1
    property int cursorWarpOnChangeWorkspace: 0
    property int cursorWarpOnToggleSpecial: 0
    property bool cursorPersistentWarps: false
    property bool cursorWarpBackAfterNonMouse: false
    property real cursorZoomFactor: 1.0
    property bool cursorZoomRigid: false

    // Propiedades reactivas: Capas
    property bool layersHogKeyboardFocus: true
    property bool allowNewTopLayersOverFullscreen: true

    // Propiedades reactivas: Renderizado y Sistema
    property int renderUseFp16: 2
    property bool renderUseShaderBlurBlend: true
    property int renderDirectScanout: 0
    property bool renderNewRenderScheduling: false
    property bool renderCmEnabled: true
    property int renderCmAutoHdr: 0
    property bool debugVfr: true

    property int bindsWorkspaceBackAndForth: 0
    property bool bindsAllowWorkspaceCycles: false
    property bool bindsHideSpecialOnWorkspaceChange: false
    property bool bindsMovefocusCyclesFullscreen: false

    property bool xwaylandEnabled: true
    property bool xwaylandZeroScaling: true
    property bool xwaylandUseNearestNeighbor: true

    property bool disableHyprlandLogo: true
    property bool disableSplash: true
    property bool focusOnActivate: false
    property bool animateManualResizes: true
    property bool animateMouseWindowdragging: false
    property bool enableSwallow: true
    property bool middleClickPaste: true
    property bool closeSpecialOnEmpty: true
    property bool mouseMoveFocusesMonitor: true
    property bool sessionLockXray: true
    property bool enableAnrDialog: false
    property int anrMissedPings: 3
    property bool noUpdateNews: true
    property bool noDonationNag: true
    property bool enforcePermissions: false

    // Shortcuts (solo lectura desde keybinduser; taskManager usado por WLogout)
    property string browser: "xdg-open https://"
    property string mail: "thunderbird"
    property string terminal: "kitty"
    property string fileManager: "xdg-open ~"
    property string calculator: "gnome-calculator"
    property string tools: "sone"
    property string taskManager: "kitty --title btm btm"

    // Helpers de conversión y acceso
    function _assignIfChanged(propName, newVal) {
        if (root[propName] !== newVal) {
            root[propName] = newVal
        }
    }

    function _hyprColorToQtHex(raw, def) { return LuaParser.hyprColorToQtHex(raw, def) }
    function _qtHexToHyprRgba(qtHex) { return LuaParser.qtHexToHyprRgba(qtHex) }
    function _readLuaField(src, path, key, defVal) { return LuaParser.readLuaField(src, path, key, defVal) }
    function _writeLuaField(src, path, key, valStr) { return LuaParser.writeLuaField(src, path, key, valStr) }

    function _lookupPath(obj, path, key) {
        if (!obj || typeof obj !== "object") return undefined
        var cur = obj
        for (var i = 0; i < path.length; i++) {
            cur = cur[path[i]]
            if (!cur || typeof cur !== "object") return undefined
        }
        return cur[key]
    }

    function _normalizeFieldValue(f, raw) {
        if (raw === undefined || raw === null) return f.default
        if (f.key === "blurVariant") {
            var variantMap = ["kawase", "frost", "ripple", "drops", "water", "fluid_jar", "prism", "heat_shimmer", "acrylic", "aurora", "haze"]
            if (typeof raw === "number" && raw >= 0 && raw < variantMap.length) return variantMap[raw]
            return String(raw)
        }
        if (f.key === "cursorNoHardwareCursors") {
            return typeof raw === "boolean" ? (raw ? 1 : 0) : Number(raw)
        }
        if (f.type === "color") return _hyprColorToQtHex(raw, f.default)
        if (f.type === "bool") return Boolean(raw)
        if (f.type === "int") return Math.round(Number(raw))
        if (f.type === "real") return Number(raw)
        return String(raw)
    }

    function getBaseDefault(propName, fallbackVal) {
        if (propName in _baseDefaults && _baseDefaults[propName] !== undefined)
            return _baseDefaults[propName]
        return fallbackVal
    }

    function resetSection(moduleId) {
        var secKey = moduleId.indexOf("hyprland_") === 0 ? moduleId.slice(9) : moduleId
        var sec = sectionSchemas[secKey]
        if (!sec) return
        root._forceReloadOnNextWrite = true
        for (var i = 0; i < sec.length; i++) {
            var s = sec[i]
            if (!s.key) continue
            var defVal = getBaseDefault(s.key, s.default)
            if (defVal !== undefined && s.key in root) {
                root[s.key] = defVal
            }
        }
    }

    // Coalescing de FileViews para arranque y recargas externas (1 pasada cada 30ms)
    property Timer reparseTimer: Timer {
        interval: 30
        repeat: false
        onTriggered: root._reparseAll()
    }

    function _scheduleReparse() {
        reparseTimer.restart()
    }

    FileView {
        id: themeFile
        path: root.hyprDir + "/defaults/theme.lua"
        watchChanges: true
        preload: true
        onLoaded: root._scheduleReparse()
        onFileChanged: reload()
    }
    FileView {
        id: inputFile
        path: root.hyprDir + "/defaults/input.lua"
        watchChanges: true
        preload: true
        onLoaded: root._scheduleReparse()
        onFileChanged: reload()
    }
    FileView {
        id: windowsFile
        path: root.hyprDir + "/defaults/windows.lua"
        watchChanges: true
        preload: true
        onLoaded: root._scheduleReparse()
        onFileChanged: reload()
    }
    FileView {
        id: keybindUserFile
        path: root.hyprDir + "/defaults/keybinduser.lua"
        watchChanges: true
        preload: true
        onLoaded: root._scheduleReparse()
        onFileChanged: reload()
    }

    FileView {
        id: themeLocalFile
        path: root.hyprLocalDir + "/theme.local.lua"
        watchChanges: true
        preload: true
        printErrors: false
        onLoaded: root._scheduleReparse()
        onLoadFailed: root._scheduleReparse()
        onFileChanged: reload()
    }
    FileView {
        id: inputLocalFile
        path: root.hyprLocalDir + "/input.local.lua"
        watchChanges: true
        preload: true
        printErrors: false
        onLoaded: root._scheduleReparse()
        onLoadFailed: root._scheduleReparse()
        onFileChanged: reload()
    }
    FileView {
        id: windowsLocalFile
        path: root.hyprLocalDir + "/windows.local.lua"
        watchChanges: true
        preload: true
        printErrors: false
        onLoaded: root._scheduleReparse()
        onLoadFailed: root._scheduleReparse()
        onFileChanged: reload()
    }
    FileView {
        id: keybindLocalFile
        path: root.hyprLocalDir + "/keybinduser.local.lua"
        watchChanges: true
        preload: true
        printErrors: false
        onLoaded: root._scheduleReparse()
        onLoadFailed: root._scheduleReparse()
        onFileChanged: reload()
    }

    Process {
        id: readProc
        command: [root.qsHelperBin, "hypr-config", "read"]
        stdout: StdioCollector {
            onStreamFinished: {
                var txt = (text || "").trim()
                if (!txt) return
                try {
                    var parsed = JSON.parse(txt)
                    root._applyParsedConfig(parsed)
                } catch (e) {
                    console.error("[HyprlandConfig] Error parseando hypr-config read:", e)
                }
            }
        }
        onExited: function(exitCode) {
            if (exitCode !== 0) {
                console.warn("[HyprlandConfig] hypr-config read exited with", exitCode)
            }
        }
    }

    function _reparseAll() {
        if (!readProc.running) {
            readProc.running = true
        } else {
            reparseTimer.restart()
        }
    }

    function _applyParsedConfig(data) {
        if (!data || !data.effective) return
        var snap = JSON.stringify(data.effective) + "|" + (inputFile.text() || "") + "|" + (inputLocalFile.text() || "")
        if (snap === root._lastEffectiveSnapshot) return
        root._lastEffectiveSnapshot = snap

        root._loading = true
        try {
            var defs = data.defaults || {}
            var eff = data.effective || {}
            var newBase = {}
            var fields = HyprlandSchema.FIELDS

            for (var i = 0; i < fields.length; i++) {
                var f = fields[i]
                if (f.key === "workspaceSwipe") continue
                var rawDef = _lookupPath(defs[f.file], f.path, f.luaKey)
                newBase[f.key] = _normalizeFieldValue(f, rawDef)

                var rawEff = _lookupPath(eff[f.file], f.path, f.luaKey)
                if (rawEff !== undefined) {
                    _assignIfChanged(f.key, _normalizeFieldValue(f, rawEff))
                } else {
                    _assignIfChanged(f.key, newBase[f.key])
                }
            }

            // Gesture hl.gesture({ action = "workspace" })
            var baseIn = inputFile.text() || ""
            var locIn = inputLocalFile.text() || ""
            var swipeDef = true
            var mBaseG = baseIn.match(/^\s*(--)?\s*hl\.gesture\s*\(\s*\{[^}]*action\s*=\s*"workspace"/m)
            if (mBaseG) swipeDef = !mBaseG[1]
            newBase["workspaceSwipe"] = swipeDef
            var swipeEff = swipeDef
            var mLocG = locIn.match(/^\s*(--)?\s*hl\.gesture\s*\(\s*\{[^}]*action\s*=\s*"workspace"/m)
            if (mLocG) swipeEff = !mLocG[1]
            _assignIfChanged("workspaceSwipe", swipeEff)

            root._baseDefaults = newBase

            // Shortcuts de keybinduser (solo lectura)
            var sc = (eff.keybinduser && eff.keybinduser.shortcuts) ? eff.keybinduser.shortcuts : {}
            if (sc["config.shortcuts.browser"] !== undefined) _assignIfChanged("browser", String(sc["config.shortcuts.browser"]))
            if (sc["config.shortcuts.mail"] !== undefined) _assignIfChanged("mail", String(sc["config.shortcuts.mail"]))
            if (sc["config.shortcuts.terminal"] !== undefined) _assignIfChanged("terminal", String(sc["config.shortcuts.terminal"]))
            if (sc["config.shortcuts.filemanager"] !== undefined) _assignIfChanged("fileManager", String(sc["config.shortcuts.filemanager"]))
            if (sc["config.shortcuts.calculator"] !== undefined) _assignIfChanged("calculator", String(sc["config.shortcuts.calculator"]))
            if (sc["config.shortcuts.tools"] !== undefined) _assignIfChanged("tools", String(sc["config.shortcuts.tools"]))
            if (sc["config.shortcuts.taskmanager"] !== undefined) _assignIfChanged("taskManager", String(sc["config.shortcuts.taskmanager"]))
        } finally {
            root._loading = false
        }
    }

    // Escritura debounceada vía qs-helper hypr-config patch + live eval
    property Timer writeLocalTimer: Timer {
        interval: 180
        repeat: false
        onTriggered: root._performWriteLocal()
    }

    function flushAllWrites() {
        if (writeLocalTimer.running) {
            writeLocalTimer.stop()
            _performWriteLocal()
        }
    }

    property var _fieldByKey: {
        var m = {}
        var fields = HyprlandSchema.FIELDS
        for (var i = 0; i < fields.length; i++) {
            m[fields[i].key] = fields[i]
        }
        return m
    }

    function _onFieldChanged(key) {
        if (root._loading) return
        if (key === "blurProportional" && blurProportional && !renderUseShaderBlurBlend) {
            renderUseShaderBlurBlend = true
        }
        var copy = Object.assign({}, root._dirtyFields)
        copy[key] = true
        root._dirtyFields = copy
        writeLocalTimer.restart()
    }

    function _setNested(obj, path, key, val) {
        var cur = obj
        for (var i = 0; i < path.length; i++) {
            var seg = path[i]
            if (!cur[seg] || typeof cur[seg] !== "object") cur[seg] = {}
            cur = cur[seg]
        }
        cur[key] = val
    }

    function _toLuaValue(val, f) {
        if (f.type === "color") return "\"" + _qtHexToHyprRgba(val) + "\""
        if (f.type === "bool") return val ? "true" : "false"
        if (f.type === "int") return String(Math.round(Number(val)))
        if (f.type === "real") return Number(val).toFixed(f.decimals !== undefined ? f.decimals : 2)
        return JSON.stringify(String(val))
    }

    function _toJsonPatchValue(val, f) {
        if (f.type === "color") return _qtHexToHyprRgba(val)
        if (f.type === "bool") return Boolean(val)
        if (f.type === "int") return Math.round(Number(val))
        if (f.type === "real") return Number(Number(val).toFixed(f.decimals !== undefined ? f.decimals : 2))
        return String(val)
    }

    function _objToLua(obj) {
        var parts = []
        var keys = Object.keys(obj)
        for (var i = 0; i < keys.length; i++) {
            var k = keys[i]
            var v = obj[k]
            if (v && typeof v === "object" && !Array.isArray(v)) {
                parts.push(k + " = " + _objToLua(v))
            } else {
                parts.push(k + " = " + v)
            }
        }
        return "{ " + parts.join(", ") + " }"
    }

    function _performWriteLocal() {
        if (root._loading) return
        var dirtyKeys = Object.keys(root._dirtyFields)
        var forceReload = root._forceReloadOnNextWrite
        root._dirtyFields = ({})
        root._forceReloadOnNextWrite = false
        if (dirtyKeys.length === 0) return

        var patchesByFile = { theme: {}, input: {}, windows: {} }
        var hasFilePatch = { theme: false, input: false, windows: false }
        var liveEvalObj = {}
        var hasLiveEval = false
        var needsReload = forceReload
        var swipeDirty = false

        for (var i = 0; i < dirtyKeys.length; i++) {
            var k = dirtyKeys[i]
            var f = root._fieldByKey[k]
            if (!f) continue

            if (f.key === "workspaceSwipe") {
                swipeDirty = true
                needsReload = true
                continue
            }

            var val = root[f.key]
            _setNested(patchesByFile[f.file], f.path, f.luaKey, _toJsonPatchValue(val, f))
            hasFilePatch[f.file] = true

            if (f.liveEval && !forceReload) {
                _setNested(liveEvalObj, f.path, f.luaKey, _toLuaValue(val, f))
                hasLiveEval = true
            } else {
                needsReload = true
            }
        }

        if (swipeDirty) {
            var inputContent = inputLocalFile.text() || ""
            var baseSwipeDef = getBaseDefault("workspaceSwipe", true)
            var mGesture = inputContent.match(/^\s*(--)?\s*hl\.gesture\s*\(\s*\{[^}]*action\s*=\s*"workspace"/m)
            if (mGesture) {
                if ((!mGesture[1]) !== workspaceSwipe) {
                    inputContent = inputContent.replace(/^(\s*)-{0,2}\s*(hl\.gesture\s*\(\s*\{[^}]*action\s*=\s*"workspace")/m,
                        workspaceSwipe ? "$1$2" : "$1--$2")
                    inputLocalFile.setText(inputContent)
                }
            } else if (workspaceSwipe !== baseSwipeDef) {
                var sepG = (inputContent.length > 0 && !inputContent.endsWith("\n")) ? "\n" : ""
                inputContent = inputContent + sepG + "\n" +
                    (workspaceSwipe
                        ? "hl.gesture({ fingers = 3, direction = \"horizontal\", action = \"workspace\" })\n"
                        : "--hl.gesture({ fingers = 3, direction = \"horizontal\", action = \"workspace\" })\n")
                inputLocalFile.setText(inputContent)
            }
        }

        var files = ["theme", "input", "windows"]
        for (var fi = 0; fi < files.length; fi++) {
            var fname = files[fi]
            if (!hasFilePatch[fname]) continue
            Quickshell.execDetached([
                root.qsHelperBin, "hypr-config", "patch",
                "--file", fname,
                "--json", JSON.stringify(patchesByFile[fname])
            ])
        }

        if (hasLiveEval && !needsReload) {
            execLua("hl.config(" + _objToLua(liveEvalObj) + ")")
        } else if (needsReload) {
            triggerReload()
        }
    }

    Component.onCompleted: {
        var fields = HyprlandSchema.FIELDS
        for (var i = 0; i < fields.length; i++) {
            (function(key) {
                var sig = key + "Changed"
                if (sig in root) {
                    root[sig].connect(function() { root._onFieldChanged(key) })
                }
            })(fields[i].key)
        }
    }

    // Debounce de recarga estructural de Hyprland
    property Timer reloadTimer: Timer {
        interval: 350
        repeat: false
        onTriggered: {
            Quickshell.execDetached(["hyprctl", "reload", "config-only"])
        }
    }

    function triggerReload() {
        reloadTimer.restart()
    }

    function execLua(luaCode) {
        if (!luaCode) return
        Quickshell.execDetached(["hyprctl", "eval", luaCode])
    }

    function snapWindowMove() {
        execLua("hl.animation({ leaf = 'windowsMove', enabled = false })")
        snapRestoreTimer.restart()
    }

    property Timer snapRestoreTimer: Timer {
        interval: 140
        repeat: false
        onTriggered: {
            HyprlandConfig.execLua("hl.animation({ leaf = 'windowsMove', enabled = true, speed = 3, bezier = 'easeInOutExpo', style = 'slide' })")
        }
    }

    // Extrae entradas de un sectionSchema conservando metadatos, traducciones y showIf.
    function pickSchemaEntries(sectionKey, keys, headerTitle, subheaderOverrides) {
        var sec = root.sectionSchemas[sectionKey] || []
        var keyMap = null
        if (keys && keys.length > 0) {
            keyMap = {}
            for (var k = 0; k < keys.length; k++) keyMap[keys[k]] = true
        }
        var picked = []
        for (var i = 0; i < sec.length; i++) {
            var entry = sec[i]
            if (keyMap && (!entry.key || !keyMap[entry.key])) continue
            var copy = Object.assign({}, entry)
            if (picked.length === 0 && headerTitle) {
                copy.header = headerTitle
                delete copy.subheader
            }
            if (subheaderOverrides && copy.key && subheaderOverrides[copy.key]) {
                copy.subheader = subheaderOverrides[copy.key]
            }
            picked.push(copy)
        }
        return picked
    }

    Component.onDestruction: {
        root.flushAllWrites()
    }
}
