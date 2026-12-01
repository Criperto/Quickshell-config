// AppService.qml — Singleton global para gestión de aplicaciones e iconos.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import CripertoShell 1.0
Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME") ?? ""
    readonly property var iconDataRoots: {
        var home = Quickshell.env("XDG_DATA_HOME") ?? (root.homeDir + "/.local/share")
        var sys  = Quickshell.env("XDG_DATA_DIRS")  ?? "/usr/local/share:/usr/share"
        var roots = [home]
        sys.split(":").forEach(function(d) { if (d && roots.indexOf(d) === -1) roots.push(d) })
        ;["/var/lib/flatpak/exports/share",
          root.homeDir + "/.local/share/flatpak/exports/share"
        ].forEach(function(d) { if (roots.indexOf(d) === -1) roots.push(d) })
        return roots
    }
    property string currentDesktop: ""
    // Chequeo sincrónico (no depende del IPC de Hyprland ni del Process de
    // detección de currentDesktop, ambos asíncronos y racy en el primer
    // boot). HYPRLAND_INSTANCE_SIGNATURE está disponible desde el arranque
    // del singleton.
    readonly property bool isHyprland: currentDesktop === "Hyprland" || !!Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")
    readonly property bool isUwsmSession: (Quickshell.env("UWSM_FINALIZE_VARNAMES") ?? "") !== ""

    Process {
        id: envDetect
        command: ["/bin/sh", "-c",
            "echo \"${XDG_CURRENT_DESKTOP:-${HYPRLAND_INSTANCE_SIGNATURE:+Hyprland}}\""]
        running: true
        stdout: SplitParser {
            onRead: (line) => {
                var v = line.trim()
                if (v) {
                    root.currentDesktop = v
                    // Diferir el parseo pesado de TODOS los .desktop con
                    // Qt.callLater: no bloquea el boot del shell; se ejecuta
                    // en el siguiente ciclo del event loop cuando la UI ya
                    // estabilizó (Panel/Background ya pintados).
                    Qt.callLater(function() {
                        xdgFilterProc.running = false
                        xdgFilterProc.running = true
                    })
                }
            }
        }
    }

    property string terminalCmd: ""

    Process {
        id: terminalDetect
        property string _detectedCmd: ""
        command: ["/bin/sh", "-c",
            "pick() { " +
            "  base=\"${1##*/}\"; " +
            "  case \"$base\" in " +
            "    kitty)             echo \"$1 --\" ;; " +
            "    wezterm)           echo \"$1 start --\" ;; " +
            "    foot)              echo \"$1\" ;; " +
            "    xdg-terminal-exec) echo \"$1\" ;; " +
            "    *)                 echo \"$1 -e\" ;; " +
            "  esac; " +
            "}; " +
            "if [ -n \"$1\" ] && command -v \"$1\" >/dev/null 2>&1; then pick \"$1\"; exit 0; fi; " +
            "if [ -n \"$TERMINAL\" ] && command -v \"$TERMINAL\" >/dev/null 2>&1; then pick \"$TERMINAL\"; exit 0; fi; " +
            "if command -v xdg-terminal-exec >/dev/null 2>&1; then pick \"xdg-terminal-exec\"; exit 0; fi; " +
            "for t in kitty ghostty alacritty foot wezterm konsole xterm; do " +
            "  command -v \"$t\" >/dev/null 2>&1 && pick \"$t\" && exit 0; " +
            "done; " +
            "exit 1",
            "_", (HyprlandConfig.terminal || "").trim()]
        running: true
        onStarted: _detectedCmd = ""
        stdout: SplitParser {
            onRead: (line) => {
                var t = line.trim()
                if (t !== "")
                    terminalDetect._detectedCmd = t
            }
        }
        onExited: (code, status) => {
            root.terminalCmd = (code === 0) ? terminalDetect._detectedCmd : ""
        }
    }

    Connections {
        target: HyprlandConfig
        function onTerminalChanged() {
            terminalDetect.running = false
            terminalDetect.running = true
        }
    }

    property var xdgHiddenIds: ({})
    property var appActions: ({})
    property var appMeta: ({})
    property var appSearchIndex: ({})
    property int appsVersion: 0
    property int iconRevision: 0
    property string lastUpdateReason: "init"
    property var updatedAppIds: ({})

    // Apps en proceso de lanzamiento (launching / macOS bounce)
    property var _launchingApps: ({})
    property int _launchVersion: 0

    Timer {
        id: _launchCleanupTimer
        interval: 1000
        repeat: true
        running: Object.keys(root._launchingApps).length > 0
        onTriggered: {
            var now = Date.now()
            var modified = false
            var map = Object.assign({}, root._launchingApps)
            for (var key in map) {
                if (now - map[key].time > 4500) {
                    delete map[key]
                    modified = true
                }
            }
            if (modified) {
                root._launchingApps = map
                root._launchVersion++
            }
        }
    }

    function markLaunching(appId, appObj) {
        if (!appId) return
        var cleanId = appId.toLowerCase().replace(/\.desktop$/i, "").replace(/^__cls:/, "")
        var map = Object.assign({}, root._launchingApps)
        var sc = appObj && appObj.startupClass ? appObj.startupClass.toLowerCase().replace(/\.desktop$/i, "") : ""
        var cmd = appObj && appObj.command && appObj.command.length > 0 ? appObj.command[0].toLowerCase() : ""
        var entry = {
            id: appId,
            cleanId: cleanId,
            startupClass: sc,
            command: cmd,
            time: Date.now()
        }
        map[cleanId] = entry
        if (sc && sc !== cleanId) map[sc] = entry
        if (appId.toLowerCase() !== cleanId) map[appId.toLowerCase()] = entry
        root._launchingApps = map
        root._launchVersion++
    }

    function markFinished(appId) {
        if (!appId) return
        if (Object.keys(root._launchingApps).length === 0) return
        var cleanId = appId.toLowerCase().replace(/\.desktop$/i, "").replace(/^__cls:/, "")
        var map = Object.assign({}, root._launchingApps)
        var found = false
        if (map[cleanId]) {
            var entry = map[cleanId]
            delete map[cleanId]
            if (entry.startupClass && map[entry.startupClass]) delete map[entry.startupClass]
            if (entry.id && map[entry.id.toLowerCase()]) delete map[entry.id.toLowerCase()]
            found = true
        } else {
            for (var k in map) {
                var it = map[k]
                if (k === cleanId || it.cleanId === cleanId || (it.startupClass && it.startupClass === cleanId)) {
                    delete map[k]
                    found = true
                }
            }
        }
        if (found) {
            root._launchingApps = map
            root._launchVersion++
        }
    }

    function isAppLaunching(appId, windowClass) {
        var _v = root._launchVersion
        if (!appId && !windowClass) return false
        var map = root._launchingApps
        if (Object.keys(map).length === 0) return false

        var cleanId = appId ? appId.toLowerCase().replace(/\.desktop$/i, "").replace(/^__cls:/, "") : ""
        if (cleanId && map[cleanId]) return true

        var cleanCls = windowClass ? windowClass.toLowerCase().replace(/\.desktop$/i, "").replace(/^__cls:/, "") : ""
        if (cleanCls && map[cleanCls]) return true

        for (var k in map) {
            var item = map[k]
            if (cleanId && (k === cleanId || item.cleanId === cleanId || item.startupClass === cleanId)) return true
            if (cleanCls && (k === cleanCls || item.cleanId === cleanCls || item.startupClass === cleanCls)) return true
        }
        return false
    }

    function _checkWindowOpened(cls, title) {
        if (!cls) return
        var clsClean = cls.toLowerCase().replace(/\.desktop$/i, "")
        markFinished(clsClean)
        var matched = appByWindowClass(cls)
        if (matched && matched.id) markFinished(matched.id)
    }

    Connections {
        target: HyprlandEvents
        function onWindowOpened(addr, ws, cls, title) {
            root._checkWindowOpened(cls, title)
        }
        function onWindowChanged() {
            if (Object.keys(root._launchingApps).length === 0) return
            if (!Hyprland.toplevels || !Hyprland.toplevels.values) return
            var tls = Hyprland.toplevels.values
            for (var i = 0; i < tls.length; i++) {
                var ipc = tls[i].lastIpcObject
                var c = (ipc && ipc["class"]) ? ipc["class"].toString() : ""
                if (c) root._checkWindowOpened(c, "")
            }
        }
    }

    Process {
        id: xdgFilterProc
        property var _tmpHidden:  ({})
        property var _tmpActions: ({})
        property var _tmpMeta:    ({})
        onRunningChanged: {
            if (running) {
                _tmpHidden  = ({})
                _tmpActions = ({})
                _tmpMeta    = ({})
            }
        }
        command: ConfigIO.resolveHelperCommand(["desktop", root.currentDesktop])
        running: false
        stdout: SplitParser {
            onRead: (line) => {
                var s = line.trim()
                if (s === "") return
                try {
                    var data = JSON.parse(s)
                    if (data.hide) xdgFilterProc._tmpHidden[data.id] = true
                    if (data.actions && data.actions.length > 0)
                        xdgFilterProc._tmpActions[data.id] = data.actions
                    xdgFilterProc._tmpMeta[data.id] = data
                    if (data.id.indexOf(".desktop") === -1) {
                        xdgFilterProc._tmpMeta[data.id + ".desktop"] = data
                    }
                    var idLower = data.id.toLowerCase()
                    xdgFilterProc._tmpMeta[idLower] = data
                    if (idLower.indexOf(".desktop") === -1) {
                        xdgFilterProc._tmpMeta[idLower + ".desktop"] = data
                    }
                    if (data.startup_class) {
                        xdgFilterProc._tmpMeta[data.startup_class] = data
                        xdgFilterProc._tmpMeta[data.startup_class.toLowerCase()] = data
                    }
                } catch(e) {}
            }
        }
        onExited: (code, status) => {
            if (code !== 0) {
                console.warn("[AppService] qs-helper desktop falló, code:", code)
                xdgFilterProc._tmpHidden  = ({})
                xdgFilterProc._tmpActions = ({})
                xdgFilterProc._tmpMeta    = ({})
                if (root.apps.length === 0)
                    _buildAppList()
                return
            }
            var changed = ({})
            if (root.appMeta && Object.keys(root.appMeta).length > 0) {
                for (var idKey in xdgFilterProc._tmpMeta) {
                    var oldM = root.appMeta[idKey]
                    var newM = xdgFilterProc._tmpMeta[idKey]
                    if (oldM && newM && (oldM.icon !== newM.icon || oldM.name !== newM.name || oldM.path !== newM.path)) {
                        changed[idKey] = true
                        var clean = idKey.replace(/\.desktop$/i, "")
                        changed[clean] = true
                        changed[idKey.toLowerCase()] = true
                        changed[clean.toLowerCase()] = true
                        if (newM.startup_class) {
                            changed[newM.startup_class] = true
                            changed[newM.startup_class.toLowerCase()] = true
                        }
                    }
                }
            }
            root.updatedAppIds = changed
            root.lastUpdateReason = "desktop"
            root.xdgHiddenIds = xdgFilterProc._tmpHidden
            root.appActions   = xdgFilterProc._tmpActions
            root.appMeta      = xdgFilterProc._tmpMeta
            _buildAppList()
        }
    }

    readonly property var schema: [
        { header: I18n.t("config.applauncher.header_search"),
          key: "search_generic_name", type: "bool", default: true,
          label: I18n.t("config.applauncher.search_generic"),
          comment: I18n.t("config.applauncher.search_generic_comment") },
        { key: "search_categories",   type: "bool", default: false,
          label: I18n.t("config.applauncher.search_categories"),
          comment: I18n.t("config.applauncher.search_categories_comment") },
        { key: "search_keywords",     type: "bool", default: false,
          label: I18n.t("config.applauncher.search_keywords"),
          comment: I18n.t("config.applauncher.search_keywords_comment") },
        { key: "enable_calculator",   type: "bool", default: true,
          label: I18n.t("config.applauncher.enable_calculator"),
          comment: I18n.t("config.applauncher.enable_calculator_comment") },
        { header: I18n.t("config.applauncher.header_clipboard"),
          key: "preview_position",    type: "enum",
          values: ["right","left","top","bottom"], default: "right",
          labels: [I18n.t("config.applauncher.preview_pos_right"),
                   I18n.t("config.applauncher.preview_pos_left"),
                   I18n.t("config.applauncher.preview_pos_top"),
                   I18n.t("config.applauncher.preview_pos_bottom")],
          label: I18n.t("config.applauncher.preview_position"),
          comment: I18n.t("config.applauncher.preview_position_comment") },
        { key: "preview_width",       type: "int", min: 80, max: 800, default: 320,
          label: I18n.t("config.applauncher.preview_width") },
        { key: "preview_height",      type: "int", min: 60, max: 600, default: 180,
          label: I18n.t("config.applauncher.preview_height") },
        { key: "show_shortcut_hint",  type: "bool", default: true,
          label: I18n.t("config.applauncher.show_hint"),
          comment: I18n.t("config.applauncher.show_hint_comment") },

        { header: I18n.t("config.applauncher.header_appearance"),
          key: "bgOpacity",           type: "real", min: 0.10, max: 1.0, default: 0.75,
          label: I18n.t("config.applauncher.bg_opacity") },
        { key: "compactRadius",       type: "int", min: -1, max: 36, default: -1,
          syncFrom: "Hyprland", suffix: " px",
          label: I18n.t("config.applauncher.compact_radius"),
          comment: I18n.t("config.applauncher.compact_radius_comment") },
        { key: "expandedRadius",      type: "int", min: -1, max: 36, default: -1,
          syncFrom: "Hyprland", suffix: " px",
          label: I18n.t("config.applauncher.expanded_radius"),
          comment: I18n.t("config.applauncher.expanded_radius_comment") },
        { key: "highlightRadius",     type: "int", min: -1, max: 36, default: 10,
          syncFrom: "Hyprland", suffix: " px",
          label: I18n.t("config.applauncher.highlight_radius"),
          comment: I18n.t("config.applauncher.highlight_radius_comment") },
        { key: "show_separator",      type: "bool", default: true,
          label: I18n.t("config.applauncher.show_separator"),
          comment: I18n.t("config.applauncher.show_separator_comment") },
        { key: "show_highlight_indicator", type: "bool", default: true,
          label: I18n.t("config.applauncher.show_highlight_indicator"),
          comment: I18n.t("config.applauncher.show_highlight_indicator_comment") },
        { key: "adaptive_highlight_contrast", type: "bool", default: true,
          label: I18n.t("config.applauncher.adaptive_highlight_contrast"),
          comment: I18n.t("config.applauncher.adaptive_highlight_contrast_comment") },
        { key: "high_contrast_highlight", type: "bool", default: false,
          showIf: "!adaptive_highlight_contrast",
          label: I18n.t("config.applauncher.high_contrast_highlight"),
          comment: I18n.t("config.applauncher.high_contrast_highlight_comment") },

        { header: I18n.t("config.applauncher.header_bangs"),
          key: "enable_bangs",        type: "bool", default: true,
          label: I18n.t("config.applauncher.enable_bangs"),
          comment: I18n.t("config.applauncher.enable_bangs_comment") },
        { key: "bangsJson",           type: "string", internal: true,
          default: JSON.stringify([
              { name: "YouTube", prefix: "!yt", url: "https://www.youtube.com/results?search_query={query}", icon: "" },
              { name: "X", prefix: "!x", url: "https://x.com/search?q={query}", icon: "" },
              { name: "Reddit", prefix: "!r", url: "https://www.reddit.com/search/?q={query}", icon: "" },
              { name: "DuckDuckGo", prefix: "!d", url: "https://duckduckgo.com/?q={query}", icon: "" },
              { name: "TikTok", prefix: "!tt", url: "https://www.tiktok.com/search?q={query}", icon: "" }
          ]),
          label: "Bangs (JSON)",
          comment: I18n.t("config.applauncher.bangs_description") },
    ]

    property bool   search_generic_name: true
    property bool   search_categories:   false
    property bool   search_keywords:     false
    property bool   enable_calculator:   true
    property bool   enable_bangs:        true
    property string preview_position:    "right"
    property int    preview_width:       320
    property int    preview_height:      180
    property bool   show_shortcut_hint:  true
    property real   bgOpacity:           0.75
    property int    compactRadius:       -1
    property int    expandedRadius:      -1
    property int    highlightRadius:     10
    property bool   show_separator:           true
    property bool   show_highlight_indicator: true
    property bool   adaptive_highlight_contrast: true
    property bool   high_contrast_highlight:     false
    property string bangsJson:           JSON.stringify([
        { name: "YouTube", prefix: "!yt", url: "https://www.youtube.com/results?search_query={query}", icon: "" },
        { name: "X", prefix: "!x", url: "https://x.com/search?q={query}", icon: "" },
        { name: "Reddit", prefix: "!r", url: "https://www.reddit.com/search/?q={query}", icon: "" },
        { name: "DuckDuckGo", prefix: "!d", url: "https://duckduckgo.com/?q={query}", icon: "" },
        { name: "TikTok", prefix: "!tt", url: "https://www.tiktok.com/search?q={query}", icon: "" }
    ])

    // Bangs: lista reactiva parseada desde bangsJson
    property var bangsList: []

    // Directorio de caché de iconos de bangs
    readonly property string _bangsCacheDir: (Quickshell.env("HOME") ?? "") + "/.cache/quickshell/bangs"

    // Cola de descargas de favicon pendientes
    property var _bangIconQueue: []
    property bool _bangIconBusy: false

    onBangsJsonChanged: {
        try {
            var parsed = JSON.parse(bangsJson)
            if (Array.isArray(parsed)) {
                bangsList = parsed
                // Disparar descarga de iconos faltantes
                Qt.callLater(function() { _queueMissingFavicons() })
            }
        } catch(e) {
            console.warn("[AppService] bangsJson parse error:", e)
        }
    }

    // Obtiene la ruta de caché del icono para un bang
    function bangIconPath(prefix) {
        var clean = prefix.replace(/[^a-zA-Z0-9]/g, "")
        return _bangsCacheDir + "/" + clean + ".png"
    }

    // Encola descargas de favicons para bangs sin icono cacheado
    function _queueMissingFavicons() {
        for (var i = 0; i < bangsList.length; i++) {
            var bang = bangsList[i]
            // extraer dominio de la url
            var domain = _extractDomain(bang.url)
            if (!domain) continue
            var path = bangIconPath(bang.prefix)
            _bangIconQueue.push({ path: path, domain: domain, prefix: bang.prefix })
        }
        if (!_bangIconBusy) _processNextBangIcon()
    }

    function _extractDomain(url) {
        try {
            // Si no tiene esquema, agregar https:// para que el regex lo parsee bien
            var normalized = url.match(/^https?:\/\//i) ? url : "https://" + url
            var m = normalized.match(/^https?:\/\/([^/?#]+)/i)
            return m ? m[1] : ""
        } catch(e) { return "" }
    }

    function _processNextBangIcon() {
        if (_bangIconQueue.length === 0) { _bangIconBusy = false; return }
        _bangIconBusy = true
        var item = _bangIconQueue.shift()
        bangIconFetchProc.targetPath = item.path
        bangIconFetchProc.domain = item.domain
        bangIconFetchProc.command = [
            "sh", "-c",
            "[ -e \"$1\" ] || curl -fsSL --create-dirs -o \"$1\" \"$2\"",
            "sh",
            item.path,
            "https://www.google.com/s2/favicons?domain=" + item.domain + "&sz=64"
        ]
        bangIconFetchProc.running = false
        bangIconFetchProc.running = true
    }

    property int faviconVersion: 0

    Timer {
        id: faviconRefreshTimer
        interval: 1000
        repeat: false
        onTriggered: {
            root.faviconVersion++
            root.bangsListChanged()
        }
    }

    // Construido en _processNextBangIcon() para evitar bindings estáticos
    Process {
        id: bangIconFetchProc
        property string targetPath: ""
        property string domain: ""
        command: ["true"]
        running: false
        onExited: {
            root._processNextBangIcon()
            root.faviconVersion++
            root.bangsListChanged()
            faviconRefreshTimer.start()
        }
    }

    // CRUD de Bangs
    function addBang(name, prefix, url) {
        var list = bangsList.slice()
        list.push({ name: name, prefix: prefix, url: url, icon: "" })
        bangsList = list
        bangsJson = JSON.stringify(list)
        faviconRefreshTimer.start()
        // Descargar favicon del nuevo bang
        var domain = _extractDomain(url)
        if (domain) {
            _bangIconQueue.push({ path: bangIconPath(prefix), domain: domain, prefix: prefix })
            if (!_bangIconBusy) _processNextBangIcon()
        }
    }

    function editBang(index, name, prefix, url) {
        if (index < 0 || index >= bangsList.length) return
        var list = bangsList.slice()
        list[index] = { name: name, prefix: prefix, url: url, icon: list[index].icon }
        bangsList = list
        bangsJson = JSON.stringify(list)
        faviconRefreshTimer.start()
        // Re-descargar favicon si la URL cambió
        var domain = _extractDomain(url)
        if (domain) {
            _bangIconQueue.push({ path: bangIconPath(prefix), domain: domain, prefix: prefix })
            if (!_bangIconBusy) _processNextBangIcon()
        }
    }

    function deleteBang(index) {
        if (index < 0 || index >= bangsList.length) return
        var list = bangsList.slice()
        list.splice(index, 1)
        bangsList = list
        bangsJson = JSON.stringify(list)
    }

    // Devuelve el bang que coincide con el input (ej: "!yt algo" → {bang, query})
    function matchBang(inputText) {
        if (!inputText || !inputText.startsWith("!")) return null
        var lower = inputText.toLowerCase()
        var list = bangsList
        for (var i = 0; i < list.length; i++) {
            var prefix = list[i].prefix.toLowerCase()
            if (lower === prefix || lower.startsWith(prefix + " ")) {
                var query = inputText.slice(list[i].prefix.length).trim()
                return { bang: list[i], query: query, index: i }
            }
        }
        // Coincidencia parcial (usuario aún escribiendo el prefijo)
        for (var j = 0; j < list.length; j++) {
            var p = list[j].prefix.toLowerCase()
            if (p.startsWith(lower)) {
                return { bang: list[j], query: "", index: j, partial: true }
            }
        }
        return null
    }

    function openBang(bang, query) {
        if (!bang || !bang.url) return
        var encoded = encodeURIComponent(query)
        var url = bang.url.replace("{query}", encoded)
        // Si no tiene esquema (http/https), forzar https:// para que
        // xdg-open la trate como URL web y no como ruta de archivo local
        if (!url.match(/^https?:\/\//i))
            url = "https://" + url
        _doLaunchShell("xdg-open '" + url.replace(/'/g, "'\\''") + "'")
    }

    readonly property real effectiveBgOpacity: GamemodeService.gamemodeActive ? 1.0 : bgOpacity
    readonly property int effectiveCompactRadius: compactRadius === -1 ? HyprlandConfig.rounding : Math.max(0, compactRadius)
    readonly property int effectiveExpandedRadius: expandedRadius === -1 ? HyprlandConfig.rounding : Math.max(0, expandedRadius)
    readonly property int effectiveHighlightRadius: highlightRadius === -1 ? HyprlandConfig.rounding : Math.max(0, highlightRadius)

    ConfigBinder { target: root; configName: "applauncher" }

    Component.onCompleted: {
        // Forzar parse inicial de bangsJson (el ConfigBinder puede haber
        // seteado la propiedad antes de que el handler onBangsJsonChanged esté listo)
        Qt.callLater(function() {
            try {
                var parsed = JSON.parse(bangsJson)
                if (Array.isArray(parsed) && parsed.length > 0) {
                    bangsList = parsed
                    _queueMissingFavicons()
                }
            } catch(e) {
                console.warn("[AppService] Component.onCompleted bangsJson parse error:", e)
            }
        })
    }

    function getActions(appId) {
        if (!appId) return []
        if (root.appActions[appId]) return root.appActions[appId]
        var idLower = appId.toLowerCase()
        if (idLower.endsWith(".desktop")) idLower = idLower.substring(0, idLower.length - 8)
        for (var key in root.appActions) {
            if (key.toLowerCase() === idLower) return root.appActions[key]
        }
        return []
    }

    function launchAction(appId, actionIndex) {
        markLaunching(appId, appById(appId))
        var uiActions = getActions(appId)
        if (!uiActions || actionIndex < 0 || actionIndex >= uiActions.length) return
        var uiAction = uiActions[actionIndex]
        if (!uiAction || !uiAction.id) return

        var app = appById(appId)
        if (app && app.isVirtual && typeof uiAction.execute === "function") {
            uiAction.execute()
            return
        }

        if (root.isHyprland) {
            if (uiAction.exec) {
                var cleanCmd = uiAction.exec.replace(/%[fFuUiIckK]/g, "").trim()
                if (cleanCmd) {
                    Hyprland.dispatch(_luaExecDispatch(_wrapUwsmShell(cleanCmd)))
                    return
                }
            }
        }

        var app = appById(appId)
        if (app) {
            var nativeActions = app.actions
            for (var i = 0; i < nativeActions.length; i++) {
                if (nativeActions[i].id === uiAction.id) {
                    nativeActions[i].execute()
                    return
                }
            }
        }

        if (!uiAction.exec) return
        var cleanCmd = uiAction.exec.replace(/%[fFuUiIckK]/g, "").trim()
        if (!cleanCmd) return
        _doLaunchShell(cleanCmd)
    }

    // Expande un valor Icon= de .desktop a candidatos ordenados.
    // Los file:// reales (índice fresco de IconResolver) van PRIMERO:
    // image://icon/ cachea el índice del tema una vez por proceso
    // (QIconLoader, sin watching) y para iconos instalados después del
    // boot devuelve un pixmap "missing" con status Ready → falso éxito
    // permanente hasta reiniciar. Con file:// primero, el icono nuevo
    // se resuelve en caliente apenas IconResolver re-escanea.
    function iconNameCandidates(iconName) {
        if (!iconName) return []
        var s = iconName.toString().trim()
        if (s.length === 0) return []

        if (s.startsWith("~/"))
            s = root.homeDir + s.substring(1)

        if (s.startsWith("/"))
            return ["file://" + s]

        if (s.startsWith("file://")) return [s]

        var base = s.replace(/\.(png|svg|svgz|xpm)$/i, "")
        var out = []

        var hasFileCands = false
        if (typeof IconResolver !== "undefined") {
            var cands = IconResolver.candidates(base)
            for (var i = 0; i < cands.length; i++) {
                out.push(cands[i])
                hasFileCands = true
            }
        }
        // Último recurso: provider QIconLoader. Solo si no se obtuvieron rutas file://
        // directas en disco para evitar advertencias de QIconLoader si no existe en el tema Qt.
        if (!hasFileCands && (typeof IconResolver === "undefined" || IconResolver.ready)) {
            var bl = base.toLowerCase()
            var lastDot = bl.lastIndexOf(".")
            var lastSeg = (lastDot !== -1 && lastDot < bl.length - 1)
                         ? bl.substring(lastDot + 1) : ""
            var canQueryTheme = (typeof IconResolver === "undefined")
            if (canQueryTheme || IconResolver.hasIcon(base)) {
                out.push("image://icon/" + base)
            }
            if (canQueryTheme || IconResolver.hasIcon(base + "-symbolic")) {
                out.push("image://icon/" + base + "-symbolic")
            }
            if (bl !== base) {
                if (canQueryTheme || IconResolver.hasIcon(bl)) {
                    out.push("image://icon/" + bl)
                }
                if (canQueryTheme || IconResolver.hasIcon(bl + "-symbolic")) {
                    out.push("image://icon/" + bl + "-symbolic")
                }
            }
            if (lastSeg !== "" && lastSeg !== bl) {
                if (canQueryTheme || IconResolver.hasIcon(lastSeg)) {
                    out.push("image://icon/" + lastSeg)
                }
                if (canQueryTheme || IconResolver.hasIcon(lastSeg + "-symbolic")) {
                    out.push("image://icon/" + lastSeg + "-symbolic")
                }
            }
        }
        return out
    }

    function resolveIcon(iconName) {
        var cands = root.iconNameCandidates(iconName)
        return cands.length > 0 ? cands[0] : ""
    }

    function iconFileCandidates(iconName) {
        if (!iconName || iconName.startsWith("/") || iconName.startsWith("file://"))
            return []

        var base       = iconName.replace(/\.(png|svg|svgz|xpm)$/i, "")
        var candidates = []
        var seen       = ({})
        function add(p) {
            var url = "file://" + p
            if (!seen[p]) {
                if (typeof IconResolver !== "undefined") {
                    if (!IconResolver.ready || !IconResolver.existingIcons[url]) {
                        return
                    }
                }
                seen[p] = true
                candidates.push(url)
            }
        }

        // Nombres a intentar: regular + simbólico (XDG Icon Naming Spec)
        var names      = [base, base + "-symbolic"]
        // Tamaños raster completos según XDG Icon Theme Spec + HiDPI @2
        var pixelSizes = ["512x512", "256x256", "128x128", "64x64", "48x48", "32x32", "22x22", "16x16"]
        var scales     = ["", "@2"]

        for (var di = 0; di < root.iconDataRoots.length; di++) {
            var iconRoot = root.iconDataRoots[di] + "/icons/hicolor"

            // Scalable (SVG) — sin @2 (los SVG escalan solos), simbólico en subdir propio
            for (var ni = 0; ni < names.length; ni++) {
                add(iconRoot + "/scalable/apps/"          + names[ni] + ".svg")
                add(iconRoot + "/scalable/apps/"          + names[ni] + ".svgz")
                add(iconRoot + "/scalable/symbolic/apps/" + names[ni] + ".svg")
            }

            // Raster: todos los tamaños × escalas × nombres
            for (var si = 0; si < pixelSizes.length; si++) {
                for (var sci = 0; sci < scales.length; sci++) {
                    var sizeDir = pixelSizes[si] + scales[sci]
                    for (var ni2 = 0; ni2 < names.length; ni2++) {
                        add(iconRoot + "/" + sizeDir + "/apps/" + names[ni2] + ".png")
                        add(iconRoot + "/" + sizeDir + "/apps/" + names[ni2] + ".svg")
                        add(iconRoot + "/" + sizeDir + "/apps/" + names[ni2] + ".xpm")
                    }
                }
            }

            // pixmaps (sin subdirectorios de tamaño, fallback histórico)
            add(root.iconDataRoots[di] + "/pixmaps/" + base + ".png")
            add(root.iconDataRoots[di] + "/pixmaps/" + base + ".svg")
            add(root.iconDataRoots[di] + "/pixmaps/" + base + ".xpm")
        }

        return candidates
    }

    property var apps: []
    property var appMap: ({})
    property bool ready: false

    signal appsReady()

    function _isLocalApp(appObj) {
        if (!appObj) return false
        var p = (appObj.path || appObj.file || appObj.entryPath || appObj.fileName || appObj.url || "").toString()
        if (p.indexOf(".local/share") !== -1 || (root.homeDir && p.indexOf(root.homeDir) !== -1)) return true
        if (appObj.id && root.appMeta[appObj.id] && root.appMeta[appObj.id].is_local) return true
        var cleanId = (appObj.id || "").replace(/\.desktop$/i, "")
        if (cleanId && root.appMeta[cleanId] && root.appMeta[cleanId].is_local) return true
        return false
    }

    function _shouldReplace(existing, candidate) {
        if (!existing) return true
        if (_isLocalApp(candidate) && !_isLocalApp(existing)) return true
        return false
    }

    property var startupWmClassMap: ({})
    property var appNameMap: ({})
    property var appLowerMap: ({})

    readonly property var _configModuleMeta: ({
        "wifi":                { id: "wifi",                titleKey: "config.modules.wifi",                fallbackTitle: "Wi-Fi",                    icon: "wifi-3.svg" },
        "bluetooth":           { id: "bluetooth",           titleKey: "config.modules.bluetooth",           fallbackTitle: "Bluetooth",                icon: "bluetooth.svg" },
        "audio":               { id: "audio",               titleKey: "config.modules.audio",               fallbackTitle: "Audio",                    icon: "audio-volume-high.svg" },
        "datetime":            { id: "datetime",            titleKey: "config.modules.datetime",            fallbackTitle: "Fecha y hora",             icon: "calendar.svg" },
        "displays":            { id: "displays",            titleKey: "config.modules.displays",            fallbackTitle: "Pantallas",                icon: "monitor.svg" },
        "energy":              { id: "energy",              titleKey: "config.modules.energy",              fallbackTitle: "Energía",                  icon: "bolt.svg" },
        "storage":             { id: "storage",             titleKey: "config.modules.storage",             fallbackTitle: "Almacenamiento",           icon: "usage.svg" },
        "language":            { id: "language",            titleKey: "config.modules.language",            fallbackTitle: "Idioma",                   icon: "language.svg" },
        "recording":           { id: "recording",           titleKey: "config.modules.recording",           fallbackTitle: "Grabación",                icon: "screen-record.svg" },
        "shortcuts":           { id: "shortcuts",           titleKey: "config.modules.shortcuts",           fallbackTitle: "Atajos",                   icon: "keyboard.svg" },
        "users":               { id: "users",               titleKey: "config.modules.users",               fallbackTitle: "Usuarios",                 icon: "settings.svg" },
        "hyprland_general":    { id: "hyprland_general",    titleKey: "config.hyprland.header_general",     fallbackTitle: "General y Bordes",         icon: "adjust.svg" },
        "hyprland_decoration": { id: "hyprland_decoration", titleKey: "config.hyprland.header_decoration",  fallbackTitle: "Decoración y Opacidad",    icon: "wallpaper.svg" },
        "hyprland_shadows":    { id: "hyprland_shadows",    titleKey: "config.hyprland.header_shadows",     fallbackTitle: "Sombras",                  icon: "visibility.svg" },
        "hyprland_blur":       { id: "hyprland_blur",       titleKey: "config.hyprland.header_blur",        fallbackTitle: "Desenfoque",               icon: "high-quality.svg" },
        "hyprland_effects":    { id: "hyprland_effects",    titleKey: "config.hyprland.header_effects",     fallbackTitle: "Efectos de Ventana",       icon: "toy.svg" },
        "hyprland_animations": { id: "hyprland_animations", titleKey: "config.hyprland.header_animations",  fallbackTitle: "Animaciones",              icon: "play.svg" },
        "hyprland_layout":     { id: "hyprland_layout",     titleKey: "config.hyprland.header_layout",      fallbackTitle: "Layouts de Mosaico",       icon: "diagram.svg" },
        "hyprland_input":      { id: "hyprland_input",      titleKey: "config.hyprland.header_input",       fallbackTitle: "Teclado y Ratón",          icon: "keyboard.svg" },
        "hyprland_touchpad":   { id: "hyprland_touchpad",   titleKey: "config.hyprland.header_touchpad",    fallbackTitle: "Touchpad, Tablet y Táctil",icon: "mouse.svg" },
        "hyprland_gestures":   { id: "hyprland_gestures",   titleKey: "config.hyprland.header_gestures",    fallbackTitle: "Gestos",                   icon: "refresh.svg" },
        "hyprland_cursor":     { id: "hyprland_cursor",     titleKey: "config.hyprland.header_cursor",      fallbackTitle: "Cursor y Zoom",            icon: "center-focus.svg" },
        "hyprland_layers":     { id: "hyprland_layers",     titleKey: "config.hyprland.header_layers",      fallbackTitle: "Capas",                    icon: "tab.svg" },
        "hyprland_render":     { id: "hyprland_render",     titleKey: "config.hyprland.header_render",      fallbackTitle: "Renderizado, GPU y Sistema",icon: "devices.svg" },
        "general":             { id: "general",             titleKey: "config.modules.general",             fallbackTitle: "General",                  icon: "adjust.svg" },
        "bar":                 { id: "bar",                 titleKey: "config.modules.bar",                 fallbackTitle: "Barra",                    icon: "tab.svg" },
        "dock":                { id: "dock",                titleKey: "config.modules.dock",                fallbackTitle: "Dock",                     icon: "dock.svg" },
        "icontheme":           { id: "icontheme",           titleKey: "config.modules.icontheme",           fallbackTitle: "Iconos",                   icon: "image.svg" },
        "fonts":               { id: "fonts",               titleKey: "config.modules.fonts",               fallbackTitle: "Fuentes",                  icon: "docs.svg" },
        "notifosd":            { id: "notifosd",            titleKey: "config.modules.notifosd",            fallbackTitle: "Notificaciones",           icon: "notifications.svg" },
        "overview":            { id: "overview",            titleKey: "config.modules.overview",            fallbackTitle: "Overview",                 icon: "activity.svg" },
        "sidepanel":           { id: "sidepanel",           titleKey: "config.modules.sidepanel",           fallbackTitle: "Side panel",               icon: "tab.svg" },
        "theme":               { id: "theme",               titleKey: "config.modules.theme",               fallbackTitle: "Tema",                     icon: "settings.svg" },
        "wallpaper":           { id: "wallpaper",           titleKey: "config.modules.wallpaper",           fallbackTitle: "Fondo de pantalla",        icon: "wallpaper.svg" },
        "lockscreen":          { id: "lockscreen",          titleKey: "config.modules.lockscreen",          fallbackTitle: "Pantalla de bloqueo",      icon: "lock.svg" },
        "wallpaper_searcher":  { id: "wallpaper_searcher",  titleKey: "config.modules.wallpaper_searcher",  fallbackTitle: "Buscador de fondos",       icon: "wallpaper.svg" },
        "applauncher":         { id: "applauncher",         titleKey: "config.modules.applauncher",         fallbackTitle: "Lanzador",                 icon: "apps.svg" },
        "weather":             { id: "weather",             titleKey: "config.modules.weather",             fallbackTitle: "Clima",                    icon: "weather/partly-cloudy-day.svg" },
        "distro":              { id: "distro",              titleKey: "config.modules.distro",              fallbackTitle: "Distribución",             icon: "lightbulb.svg" },
        "dotfiles":            { id: "dotfiles",            titleKey: "config.modules.dotfiles",            fallbackTitle: "Dotfiles",                 icon: "folder.svg" },
        "thispc":              { id: "thispc",              titleKey: "config.modules.thispc",              fallbackTitle: "Este equipo",              icon: "devices.svg" }
    })

    function _buildConfigAppActions() {
        var actions = []
        var recents = (typeof ConfigAppState !== "undefined" && ConfigAppState.recentModuleIds) ? ConfigAppState.recentModuleIds : []
        if (!recents || recents.length === 0) {
            recents = (typeof ConfigAppState !== "undefined" && ConfigAppState.defaultModuleIds)
                ? ConfigAppState.defaultModuleIds
                : ["audio", "wifi", "bluetooth", "displays", "theme", "wallpaper", "shortcuts", "thispc"]
        }

        for (var i = 0; i < recents.length; i++) {
            var mid = recents[i]
            var lookupId = (mid === "hyprland") ? "hyprland_general" : mid
            if (lookupId === "bluetooth" && !BluetoothState.available) continue
            var meta = _configModuleMeta[lookupId]
            if (!meta) continue
            var title = (lookupId === "wifi" && !WifiState.wifiAvailable)
                ? I18n.t("config.modules.ethernet", "Ethernet")
                : I18n.t(meta.titleKey, meta.fallbackTitle)
            actions.push({
                id: mid,
                name: title,
                exec: "qs -c CripertoShell ipc call configApp select " + mid,
                execute: (function(targetId) {
                    return function() {
                        ConfigAppState.selectWindow(targetId)
                        if (ConfigAppState.visible) root._markConfigAppFinished()
                    }
                })(mid)
            })
        }
        return actions
    }

    function _updateConfigAppActions() {
        var newActions = _buildConfigAppActions()
        var targets = ["quickshell-config.desktop", "quickshell-config", "qs-config.desktop", "qs-config"]
        for (var i = 0; i < targets.length; i++) {
            var t = targets[i]
            root.appActions[t] = newActions
            if (root.appMap && root.appMap[t]) {
                root.appMap[t].actions = newActions
            }
        }
    }

    Connections {
        target: BluetoothState
        function onAvailableChanged() {
            root._updateConfigAppActions()
        }
    }

    Connections {
        target: WifiState
        function onWifiAvailableChanged() {
            root._updateConfigAppActions()
        }
    }

    function _buildWallpaperSearcherActions() {
        var actions = []
        var serviceDefs = [
            { id: "yande.re", name: I18n.t("wallpaper_searcher.actions.yande_re", "yande.re") },
            { id: "konachan", name: I18n.t("wallpaper_searcher.actions.konachan", "Konachan") },
            { id: "safebooru", name: I18n.t("wallpaper_searcher.actions.safebooru", "Safebooru") },
            { id: "danbooru", name: I18n.t("wallpaper_searcher.actions.danbooru", "Danbooru") },
            { id: "wallhaven.cc", name: I18n.t("wallpaper_searcher.actions.wallhaven", "Wallhaven") }
        ]

        for (var i = 0; i < serviceDefs.length; i++) {
            var s = serviceDefs[i]
            actions.push({
                id: "ws-action-" + s.id,
                name: s.name,
                exec: "qs -c CripertoShell ipc call panel sidepanelWallpapersWithProvider " + s.id,
                execute: (function(targetProvider) {
                    return function() { root.launchWallpaperSearcher(targetProvider) }
                })(s.id)
            })
        }
        return actions
    }

    function launchWallpaperSearcher(provider) {
        var targetProvider = (provider && typeof provider === "string") ? provider : ""
        SidePanelConfig.openWithSubmenu("wallpapers", targetProvider)
    }

    function launchShortcutsViewer() {
        var home = Quickshell.env("HOME") || ""
        var shellRoot = Quickshell.shellDir ? Quickshell.shellDir.toString().replace("file://", "") : ((Quickshell.env("XDG_CONFIG_HOME") || (home + "/.config")) + "/quickshell/CripertoShell")
        var svPath = shellRoot + "/modules/shortcuts_viewer/shortcuts-viewer.qml"

        var isRunning = false
        if (root.isHyprland) {
            var tls = Hyprland.toplevels ? Hyprland.toplevels.values : []
            for (var i = 0; i < tls.length; i++) {
                var t = tls[i]
                var ttl = (t && t.title) ? t.title.toString() : ""
                var cls = (t && t.lastIpcObject && t.lastIpcObject.class) ? t.lastIpcObject.class.toString() : ""
                if (ttl === "qs-shortcuts-viewer" || cls === "qs-shortcuts-viewer") {
                    isRunning = true
                    var a = t.address || ""
                    if (a && !a.startsWith("0x")) a = "0x" + a
                    if (a) {
                        Hyprland.dispatch("hl.dsp.focus({window=\"address:" + a + "\"})")
                    } else {
                        Hyprland.dispatch("hl.dsp.focus({window=\"title:qs-shortcuts-viewer\"})")
                    }
                    break
                }
            }
        }

        if (!isRunning) {
            var qmlImport = home + "/.config/quickshell:" + home + "/.config"
            Quickshell.execDetached([
                "env",
                "-u", "QS_CONFIG_NAME",
                "QML_IMPORT_PATH=" + qmlImport,
                "qs",
                "-p",
                svPath
            ])
        }
    }

    function _getVirtualDesktopEntries() {
        var vEntries = []

        // ConfigApp Virtual Desktop Entry
        var configName = I18n.t("config.schema.title", "Settings")
        var configGeneric = I18n.t("config.schema.subtitle", "System settings")
        var configComment = "Configuración y ajustes del sistema de Quickshell"
        var configActions = _buildConfigAppActions()

        var configEntry = {
            id: "quickshell-config.desktop",
            name: configName,
            generic: configGeneric,
            comment: configComment,
            icon: "preferences-system",
            command: ["qs", "-c", "CripertoShell", "ipc", "call", "configApp", "open"],
            exec: "qs -c CripertoShell ipc call configApp open",
            startupClass: "qs-config",
            noDisplay: false,
            runInTerminal: false,
            isVirtual: true,
            execute: function() {
                ConfigAppState.openWindow()
                if (ConfigAppState.visible) root._markConfigAppFinished()
            },
            actions: configActions
        }

        var configMeta = {
            id: "quickshell-config.desktop",
            name: configName,
            generic: configGeneric,
            cats: ["Settings", "DesktopSettings", "System"],
            kw: ["config", "configuracion", "settings", "ajustes", "preferencias", "opciones",
                 "audio", "wifi", "bluetooth", "pantallas", "monitores", "tema", "wallpaper",
                 "fondos", "atajos", "teclado", "bateria", "energia", "almacenamiento", "quickshell", "qs-config"],
            icon: "preferences-system",
            startup_class: "qs-config",
            is_local: true
        }

        vEntries.push({
            entry: configEntry,
            meta: configMeta,
            aliases: ["qs-config.desktop", "quickshell-config", "qs-config"]
        })

        // Wallpaper Searcher Virtual Desktop Entry
        var wsName = I18n.t("wallpaper_searcher.header.title", "Buscador de Wallpapers")
        var wsGeneric = I18n.t("wallpaper_searcher.header.subtitle", "Explorador interactivo de wallpapers y arte")
        var wsComment = I18n.t("wallpaper_searcher.comment", "Buscador y explorador interactivo de wallpapers online (Booru / Wallhaven)")
        var wsActions = _buildWallpaperSearcherActions()

        var wsEntry = {
            id: "quickshell-wallpaper-searcher.desktop",
            name: wsName,
            generic: wsGeneric,
            comment: wsComment,
            icon: "preferences-desktop-wallpaper",
            command: ["qs", "-c", "CripertoShell", "ipc", "call", "panel", "sidepanelWallpapers"],
            exec: "qs -c CripertoShell ipc call panel sidepanelWallpapers",
            startupClass: "qs-sidepanel",
            noDisplay: false,
            runInTerminal: false,
            isVirtual: true,
            execute: function() {
                root.launchWallpaperSearcher()
            },
            actions: wsActions
        }

        var wsMeta = {
            id: "quickshell-wallpaper-searcher.desktop",
            name: wsName,
            generic: wsGeneric,
            cats: ["Graphics", "Network", "Settings"],
            kw: ["wallpaper", "wallpapers", "fondos", "fondo", "booru", "yande.re", "konachan",
                 "safebooru", "danbooru", "wallhaven", "anime", "arte", "imagenes", "fotos",
                 "descargar", "searcher", "buscador", "sidepanel"],
            icon: "preferences-desktop-wallpaper",
            startup_class: "qs-sidepanel",
            is_local: true
        }

        vEntries.push({
            entry: wsEntry,
            meta: wsMeta,
            aliases: ["qs-wallpaper-searcher.desktop", "quickshell-wallpaper-searcher", "qs-wallpaper-searcher", "wallpaper-searcher"]
        })

        // Wallpaper Selector Virtual Desktop Entry ("Cambiar wallpaper")
        var wselName = I18n.t("wallpaper.selector_title", "Cambiar wallpaper")
        var wselGeneric = I18n.t("wallpaper.selector_subtitle", "Seleccionar fondo de pantalla")
        var wselComment = I18n.t("wallpaper.selector_comment", "Selector interactivo de fondo de pantalla")

        var wselEntry = {
            id: "quickshell-wallpaper-selector.desktop",
            name: wselName,
            generic: wselGeneric,
            comment: wselComment,
            icon: "preferences-desktop-wallpaper",
            command: ["qs", "-c", "CripertoShell", "ipc", "call", "wallpaper", "toggle"],
            exec: "qs -c CripertoShell ipc call wallpaper toggle",
            startupClass: "qs-wallpaper-selector",
            noDisplay: false,
            runInTerminal: false,
            isVirtual: true,
            execute: function() {
                if (typeof WallpaperConfig !== "undefined") {
                    WallpaperConfig.toggleSelector()
                } else {
                    Quickshell.execDetached(["qs", "-c", "CripertoShell", "ipc", "call", "wallpaper", "toggle"])
                }
            },
            actions: []
        }

        var wselMeta = {
            id: "quickshell-wallpaper-selector.desktop",
            name: wselName,
            generic: wselGeneric,
            cats: ["Graphics", "Settings", "DesktopSettings"],
            kw: ["wallpaper", "wallpapers", "fondo", "fondos", "cambiar", "seleccionar", "selector", "pantalla", "background", "qs-wallpaper-selector"],
            icon: "preferences-desktop-wallpaper",
            startup_class: "qs-wallpaper-selector",
            is_local: true
        }

        vEntries.push({
            entry: wselEntry,
            meta: wselMeta,
            aliases: ["qs-wallpaper-selector.desktop", "quickshell-wallpaper-selector", "qs-wallpaper-selector", "wallpaper-selector", "cambiar-wallpaper"]
        })

        // Shortcuts Viewer Virtual Desktop Entry ("Atajos del sistema")
        var home = Quickshell.env("HOME") || ""
        var shellRoot = Quickshell.shellDir ? Quickshell.shellDir.toString().replace("file://", "") : ((Quickshell.env("XDG_CONFIG_HOME") || (home + "/.config")) + "/quickshell/CripertoShell")
        var qmlImport = home + "/.config/quickshell:" + home + "/.config"
        var svPath = shellRoot + "/modules/shortcuts_viewer/shortcuts-viewer.qml"
        var svName = I18n.t("launcher.shortcuts_viewer.title", "Atajos del sistema")
        var svGeneric = I18n.t("launcher.shortcuts_viewer.subtitle", "Visor de atajos de teclado")
        var svComment = I18n.t("launcher.shortcuts_viewer.comment", "Visualizador interactivo de atajos de teclado del sistema")

        var svEntry = {
            id: "quickshell-shortcuts-viewer.desktop",
            name: svName,
            generic: svGeneric,
            comment: svComment,
            icon: "preferences-desktop-keyboard-shortcuts",
            command: ["env", "-u", "QS_CONFIG_NAME", "QML_IMPORT_PATH=" + qmlImport, "qs", "-p", svPath],
            exec: "env -u QS_CONFIG_NAME QML_IMPORT_PATH=\"" + qmlImport + "\" qs -p " + svPath,
            startupClass: "qs-shortcuts-viewer",
            noDisplay: false,
            runInTerminal: false,
            isVirtual: true,
            execute: function() {
                root.launchShortcutsViewer()
            },
            actions: []
        }

        var svMeta = {
            id: "quickshell-shortcuts-viewer.desktop",
            name: svName,
            generic: svGeneric,
            cats: ["Utility", "Settings", "System"],
            kw: ["shortcuts", "atajos", "teclas", "teclado", "keyboard", "viewer", "visor", "combinaciones", "keybinds", "qs-shortcuts-viewer"],
            icon: "preferences-desktop-keyboard-shortcuts",
            startup_class: "qs-shortcuts-viewer",
            is_local: true
        }

        vEntries.push({
            entry: svEntry,
            meta: svMeta,
            aliases: ["qs-shortcuts-viewer.desktop", "quickshell-shortcuts-viewer", "qs-shortcuts-viewer", "shortcuts-viewer", "atajos-sistema", "atajos-del-sistema"]
        })

        return vEntries
    }

    function cleanSearchText(str) {
        if (!str) return ""
        return String(str).normalize("NFD")
                  .replace(/[\u0300-\u036f]/g, "")
                  .toLowerCase()
                  .replace(/[.,\/#!$%\^&\*;:{}=\-_`~()]/g, "")
    }

    function _buildAppList() {
        var all = DesktopEntries.applications.values
        var map  = ({})
        var wmMap = ({})
        var nameMap = ({})
        var lowerMap = ({})
        for (var i = 0; i < all.length; i++) {
            var app = all[i]
            if (app.noDisplay === true) continue
            var appId = (typeof app.id === "string") ? app.id : ""
            if (!appId || root.xdgHiddenIds[appId]) continue

            if (_shouldReplace(map[appId], app)) {
                map[appId] = app
            }

            var idLower = appId.toLowerCase()
            if (_shouldReplace(lowerMap[idLower], app)) {
                lowerMap[idLower] = app
            }
            if (idLower.endsWith(".desktop")) {
                var withoutDesktop = idLower.substring(0, idLower.length - 8)
                if (_shouldReplace(lowerMap[withoutDesktop], app)) {
                    lowerMap[withoutDesktop] = app
                }
            }

            if (app.name && typeof app.name === "string") {
                var nameKey = app.name.toLowerCase()
                if (_shouldReplace(nameMap[nameKey], app)) {
                    nameMap[nameKey] = app
                }
            }

            if (app.startupClass && typeof app.startupClass === "string") {
                var sc = app.startupClass.trim()
                if (sc.length > 0) {
                    if (_shouldReplace(wmMap[sc], app)) {
                        wmMap[sc] = app
                    }
                    var scLower = sc.toLowerCase()
                    if (_shouldReplace(wmMap[scLower], app)) {
                        wmMap[scLower] = app
                    }
                }
            }
        }

        // Inyectar entradas .desktop virtuales
        var vEntries = root._getVirtualDesktopEntries()
        for (var vi = 0; vi < vEntries.length; vi++) {
            var vItem = vEntries[vi]
            var vApp = vItem.entry
            var vId = vApp.id
            var vIdLower = vId.toLowerCase()

            map[vId] = vApp
            lowerMap[vIdLower] = vApp
            if (vIdLower.endsWith(".desktop")) {
                var vWithout = vIdLower.substring(0, vIdLower.length - 8)
                lowerMap[vWithout] = vApp
                map[vWithout] = vApp
            }

            if (vApp.name) {
                nameMap[vApp.name.toLowerCase()] = vApp
            }

            if (vApp.startupClass) {
                var vSc = vApp.startupClass.trim()
                wmMap[vSc] = vApp
                wmMap[vSc.toLowerCase()] = vApp
            }

            root.appActions[vId] = vApp.actions || []
            root.appMeta[vId] = vItem.meta || {}
            root.appMeta[vIdLower] = vItem.meta || {}

            for (var ai = 0; ai < vItem.aliases.length; ai++) {
                var alias = vItem.aliases[ai]
                var aliasLower = alias.toLowerCase()
                map[alias] = vApp
                lowerMap[aliasLower] = vApp
                wmMap[alias] = vApp
                wmMap[aliasLower] = vApp
                root.appActions[alias] = vApp.actions || []
                root.appMeta[alias] = vItem.meta || {}
                root.appMeta[aliasLower] = vItem.meta || {}
            }
        }

        var list = []
        var searchIdx = ({})
        var seenInList = ({})
        for (var k in map) {
            var mItem = map[k]
            var primaryId = mItem.id || k
            if (!seenInList[primaryId]) {
                seenInList[primaryId] = true
                list.push(mItem)
                var mMeta = root.appMeta[primaryId] || root.appMeta[primaryId.toLowerCase()] || {}
                searchIdx[primaryId] = {
                    _normName: root.cleanSearchText(mItem.name || ""),
                    _normGeneric: root.cleanSearchText(mMeta.generic || mItem.generic || ""),
                    _normKeywords: root.cleanSearchText((mMeta.kw || []).join(" ")),
                    _normComment: root.cleanSearchText(mItem.comment || ""),
                    _normExec: root.cleanSearchText(mItem.exec || "")
                }
            }
        }
        list.sort((a, b) => (a.name || "").toLowerCase().localeCompare((b.name || "").toLowerCase()))
        root.appSearchIndex = searchIdx
        root.apps   = list
        root.appMap = map
        root.appNameMap = nameMap
        root.appLowerMap = lowerMap
        root.startupWmClassMap = wmMap
        root._clearCacheStore(root._windowClassCacheStore)
        root._clearCacheStore(root._iconCandidatesCacheStore)
        root.appsVersion++
        root.iconRevision++
        root.ready  = true
        root.appsReady()
    }

    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() { xdgRefreshTimer.restart() }
    }

    Connections {
        target: I18n
        function onCurrentLanguageChanged() {
            root._buildAppList()
        }
    }

    function _markConfigAppFinished() {
        root.markFinished("quickshell-config.desktop")
        root.markFinished("quickshell-config")
        root.markFinished("qs-config.desktop")
        root.markFinished("qs-config")
    }

    Connections {
        target: ConfigAppState
        function onRecentModuleIdsChanged() {
            root._updateConfigAppActions()
        }
        function onVisibleChanged() {
            if (ConfigAppState.visible) {
                root._markConfigAppFinished()
            }
        }
    }

    // Instalar/desinstalar apps dispara varios valuesChanged seguidos.
    // Debounce + re-parseo completo para traer hide/actions/meta frescos
    // de las apps nuevas (onExited de xdgFilterProc llama a _buildAppList).
    Timer {
        id: xdgRefreshTimer
        interval: 800
        repeat: false
        onTriggered: {
            xdgFilterProc.running = false
            xdgFilterProc.running = true
        }
    }

    Connections {
        target: IconResolver
        function onResolvedChanged() {
            root.lastUpdateReason = "theme"
            root._clearCacheStore(root._iconCandidatesCacheStore)
            root._clearCacheStore(root._windowClassCacheStore)
            root.iconRevision++
            root.appsVersion++
            root.appsReady()
        }
    }

    function resolveApp(appObj, appId) {
        if (appObj) return appObj
        if (!appId) return null
        var direct = root.appById(appId)
        if (direct) return direct
        var clean = String(appId).replace(/^__cls:/, "")
        return clean ? root.appByWindowClass(clean) : null
    }

    function appById(id) {
        if (!id) return null
        if (root.appMap[id]) return root.appMap[id]
        var lower = id.toLowerCase()
        if (root.appLowerMap[lower]) return root.appLowerMap[lower]
        if (root.appMap[id + ".desktop"]) return root.appMap[id + ".desktop"]
        if (id.endsWith(".desktop")) {
            var without = id.substring(0, id.length - 8)
            if (root.appMap[without]) return root.appMap[without]
        }
        return null
    }

    readonly property var _rdnsSkip: ({"org":1,"com":1,"io":1,"net":1,"dev":1,
                                        "app":1,"info":1,"co":1,"me":1,"sh":1})

    function _nameVariants(name) {
    if (!name) return []
    var lower = name.toLowerCase()
    var seen = ({})
    var out = []
    
    function add(s) {
        if (s && !seen[s] && s.length >= 2 && !/[\s*]/.test(s) && !/^\d+$/.test(s))
            { seen[s] = true; out.push(s) }
    }
    function addBoth(s) { add(s); add((s || "").replace(/_/g, "-")) }

    // PRIORIDAD 0: Mapeo explícito de Steam Apps
    // "steam_app_4162040" / "steam-app-4162040" → "steam_icon_4162040"
    var steamMatch = lower.match(/^steam[-_]app[-_](\d+)$/i)
    if (steamMatch) {
        var appIdStr = steamMatch[1]
        addBoth("steam_icon_" + appIdStr)
        addBoth("steam_app_" + appIdStr)
        return out
    }

    // PRIORIDAD 1: Nombre base limpio (sin versiones, sin sufijos)
    // "Minecraft* 26.1.2" → "minecraft"
    // "discord-canary-0.1.2" → "discord-canary" → "discord"
    var baseName = lower
        .replace(/\*/g, "")                    // quitar asteriscos
        .split(/\s+/)[0]                       // tomar primer token (antes de espacio)
        .replace(/[-_.]?\d+(\.\d+)*$/i, "")    // quitar versión al final
        .replace(/[-_]?(alpha|beta|rc|dev|prod|canary|ptb)\d*$/i, "") // quitar tags
        .replace(/[-_.]+$/, "")                // limpiar separadores finales
    
    if (baseName && baseName.length >= 2) {
        addBoth(baseName)
    }

    // PRIORIDAD 2: Primer segmento alfabético
    // "steam-12345" → "steam"
    // "app.zen_browser.zen" → "app"
    var segments = lower.replace(/\*/g, "").split(/[-_.\s]+/)
    for (var seg of segments) {
        if (/^[a-z]/i.test(seg) && !/^\d+$/.test(seg) && seg.length >= 2) {
            addBoth(seg)
            break  // solo el primero
        }
    }

    // PRIORIDAD 3: Nombre original (si es válido)
    addBoth(lower)
    // Case original también: el FS es case-sensitive y algunas claves
    // del índice están en lowercase tras stripping. Cubre nombres como
    // "org.gnome.Nautilus" → el FS tiene exactamente ese case.
    if (name !== lower) addBoth(name)

    // PRIORIDAD 4: Variantes con espacios convertidos
    if (/\s/.test(lower)) {
        var noSp = lower.replace(/\*/g, "").replace(/\s+/g, "-")
        addBoth(noSp)
        addBoth(lower.replace(/\*/g, "").replace(/\s+/g, "_"))
    }

    // PRIORIDAD 5: Segmentos RDNS (último segmento primero)
    var sanitized = lower.replace(/\*/g, "").split(/\s+/)[0]
    var parts = sanitized.split(".")
    if (parts.length > 1) {
        // Último segmento (más específico)
        add(parts[parts.length - 1])
        
        // Prefijos RDNS (evitando genéricos)
        var prefix = parts.slice(0, -1).join(".")
        if (!root._rdnsSkip[prefix]) addBoth(prefix)
        
        // Primer segmento
        var first = parts[0]
        if (!root._rdnsSkip[first]) addBoth(first)
    }

    // PRIORIDAD 6: Solo letras (fallback extremo)
    var lettersOnly = sanitized.replace(/[^a-z]/gi, "")
    if (lettersOnly && lettersOnly.length >= 3 && !seen[lettersOnly]) {
        addBoth(lettersOnly)
    }

    return out
}

    readonly property var _windowClassCacheStore: ({ map: {}, order: [] })
    readonly property var _iconCandidatesCacheStore: ({ map: {}, order: [] })

    function _clearCacheStore(store) {
        for (var k in store.map) delete store.map[k]
        store.order.length = 0
    }

    function _putCacheStore(store, key, val, maxEntries) {
        if (!(key in store.map)) {
            if (store.order.length >= maxEntries) {
                var oldest = store.order.shift()
                if (oldest !== undefined) delete store.map[oldest]
            }
            store.order.push(key)
        }
        store.map[key] = val
    }

    function appByWindowClass(cls, title) {
        if (!cls && !title) return null
        var tStr = (title || "").toString()
        var cStr = (cls || "").toString()
        if (cStr.startsWith("__cls:")) cStr = cStr.substring(6)
        if (tStr === "qs-config" || cStr === "qs-config" || (cStr === "org.quickshell" && tStr === "qs-config")) {
            return root.appById("quickshell-config.desktop")
        }
        if (tStr === "qs-shortcuts-viewer" || cStr === "qs-shortcuts-viewer" || (cStr === "org.quickshell" && tStr === "qs-shortcuts-viewer")) {
            return root.appById("quickshell-shortcuts-viewer.desktop")
        }
        var clsLower = cStr.toLowerCase()

        if (clsLower in root._windowClassCacheStore.map) {
            return root._windowClassCacheStore.map[clsLower]
        }

        var result = _resolveAppByWindowClass(clsLower, cStr)
        root._putCacheStore(root._windowClassCacheStore, clsLower, result, 200)
        return result
    }

    function _resolveAppByWindowClass(clsLower, cls) {
        if (!cls) return null

        if (clsLower === "qs-config" || clsLower === "quickshell-config") {
            return root.appById("quickshell-config.desktop")
        }
        if (clsLower === "qs-shortcuts-viewer" || clsLower === "quickshell-shortcuts-viewer") {
            return root.appById("quickshell-shortcuts-viewer.desktop")
        }

        var isSteamApp = /^steam[-_]app[-_]\d+$/i.test(clsLower)

        // 1. Coincidencia exacta por StartupWMClass (mapa O(1) del estándar XDG)
        if (cls in root.startupWmClassMap) {
            var appSc = root.startupWmClassMap[cls]
            if (!isSteamApp || (appSc.id !== "steam.desktop" && appSc.id !== "steam"))
                return appSc
        }
        if (clsLower in root.startupWmClassMap) {
            var appScL = root.startupWmClassMap[clsLower]
            if (!isSteamApp || (appScL.id !== "steam.desktop" && appScL.id !== "steam"))
                return appScL
        }

        // 2. Coincidencia directa por Desktop Entry ID, lowerMap, nameMap o variantes en O(1)
        var variants = _nameVariants(cls)
        for (var v = 0; v < variants.length; v++) {
            var q = variants[v]
            if (q in root.appMap) {
                var mApp = root.appMap[q]
                if (isSteamApp && (mApp.id === "steam.desktop" || mApp.id === "steam")) continue
                return mApp
            }
            if (q in root.appLowerMap) {
                var mAppL = root.appLowerMap[q]
                if (isSteamApp && (mAppL.id === "steam.desktop" || mAppL.id === "steam")) continue
                return mAppL
            }
            if (q in root.startupWmClassMap) {
                var mApp2 = root.startupWmClassMap[q]
                if (isSteamApp && (mApp2.id === "steam.desktop" || mApp2.id === "steam")) continue
                return mApp2
            }
            if (q in root.appNameMap) {
                var mAppName = root.appNameMap[q]
                if (isSteamApp && (mAppName.id === "steam.desktop" || mAppName.id === "steam")) continue
                return mAppName
            }
        }

        // Si es una ventana de juego de Steam (steam_app_<id>), NUNCA matchear difusamente contra steam.desktop
        if (isSteamApp) return null

        // 3. Fallback limpio de nombres rDNS (ej. org.gnome.Nautilus -> nautilus)
        if (clsLower.indexOf(".") !== -1) {
            var parts = clsLower.split(".")
            var lastPart = parts[parts.length - 1]
            if (lastPart && lastPart.length >= 3) {
                if (lastPart in root.appMap) return root.appMap[lastPart]
                if (lastPart in root.appLowerMap) return root.appLowerMap[lastPart]
                if (lastPart in root.appNameMap) return root.appNameMap[lastPart]
            }
        }

        return null
    }

    function appIconName(appObj, idOrClass) {
        var id = idOrClass || (appObj ? appObj.id : "")
        if (id) {
            var cleanId = id.replace(/\.desktop$/i, "")
            var idLower = id.toLowerCase()
            var cleanLower = cleanId.toLowerCase()
            var meta = root.appMeta[id] || root.appMeta[cleanId] || root.appMeta[idLower] || root.appMeta[cleanLower]
            if (meta && meta.icon) return meta.icon
        }
        if (appObj) {
            if (appObj.id) {
                var aId = appObj.id
                var aCleanId = aId.replace(/\.desktop$/i, "")
                var aIdLower = aId.toLowerCase()
                var aCleanLower = aCleanId.toLowerCase()
                var aMeta = root.appMeta[aId] || root.appMeta[aCleanId] || root.appMeta[aIdLower] || root.appMeta[aCleanLower]
                if (aMeta && aMeta.icon) return aMeta.icon
            }
            if (appObj.startupClass) {
                var sc = appObj.startupClass
                var scMeta = root.appMeta[sc] || root.appMeta[sc.toLowerCase()]
                if (scMeta && scMeta.icon) return scMeta.icon
            }
            if (appObj.icon) return appObj.icon
        }
        return ""
    }

    function iconCandidates(classOrId) {
        if (!classOrId) return []
        var query = (typeof classOrId === "object" && classOrId !== null)
            ? (classOrId.id || classOrId.icon || classOrId.appId || "")
            : classOrId.toString()
        if (!query) return []
        var key = query.toLowerCase()
        if (key in root._iconCandidatesCacheStore.map) {
            return root._iconCandidatesCacheStore.map[key]
        }
        var res = _resolveIconCandidates(query)
        if (typeof IconResolver !== "undefined" && IconResolver.ready) {
            root._putCacheStore(root._iconCandidatesCacheStore, key, res, 400)
        }
        return res
    }

    function _resolveIconCandidates(classOrId) {
        if (!classOrId) return []
        var srcs = []
        var seen = ({})
        function add(url) {
            if (url && !seen[url]) { seen[url] = true; srcs.push(url) }
        }

        var cidLower = classOrId.toLowerCase()
        if (cidLower === "qs-config" || cidLower === "quickshell-config" || cidLower === "quickshell-config.desktop" || cidLower === "qs-config.desktop") {
            var prefCands = iconNameCandidates("preferences-system")
            for (var pi = 0; pi < prefCands.length; pi++) add(prefCands[pi])
            var fallbackSvg = Theme.iconsPath.startsWith("file://") ? (Theme.iconsPath + "settings.svg") : ("file://" + Theme.iconsPath + "settings.svg")
            add(fallbackSvg)
            return srcs
        }
        if (cidLower === "qs-wallpaper-searcher" || cidLower === "quickshell-wallpaper-searcher" || cidLower === "quickshell-wallpaper-searcher.desktop" || cidLower === "qs-wallpaper-searcher.desktop" || cidLower === "wallpaper-searcher") {
            var wsPrefCands = iconNameCandidates("preferences-desktop-wallpaper")
            for (var wpi = 0; wpi < wsPrefCands.length; wpi++) add(wsPrefCands[wpi])
            var wsImgCands = iconNameCandidates("image-x-generic")
            for (var wii = 0; wii < wsImgCands.length; wii++) add(wsImgCands[wii])
            var wsFallbackSvg = Theme.iconsPath.startsWith("file://") ? (Theme.iconsPath + "wallpaper.svg") : ("file://" + Theme.iconsPath + "wallpaper.svg")
            add(wsFallbackSvg)
            return srcs
        }
        if (cidLower === "qs-wallpaper-selector" || cidLower === "quickshell-wallpaper-selector" || cidLower === "quickshell-wallpaper-selector.desktop" || cidLower === "qs-wallpaper-selector.desktop" || cidLower === "wallpaper-selector") {
            var wselPrefCands = iconNameCandidates("preferences-desktop-wallpaper")
            for (var wselpi = 0; wselpi < wselPrefCands.length; wselpi++) add(wselPrefCands[wselpi])
            var wselImgCands = iconNameCandidates("image-x-generic")
            for (var wselii = 0; wselii < wselImgCands.length; wselii++) add(wselImgCands[wselii])
            var wselFallbackSvg = Theme.iconsPath.startsWith("file://") ? (Theme.iconsPath + "wallpaper.svg") : ("file://" + Theme.iconsPath + "wallpaper.svg")
            add(wselFallbackSvg)
            return srcs
        }
        if (cidLower === "qs-shortcuts-viewer" || cidLower === "quickshell-shortcuts-viewer" || cidLower === "quickshell-shortcuts-viewer.desktop" || cidLower === "qs-shortcuts-viewer.desktop" || cidLower === "shortcuts-viewer") {
            var scPrefCands = iconNameCandidates("preferences-desktop-keyboard-shortcuts")
            for (var sci = 0; sci < scPrefCands.length; sci++) add(scPrefCands[sci])
            var scKbdCands = iconNameCandidates("input-keyboard")
            for (var ski = 0; ski < scKbdCands.length; ski++) add(scKbdCands[ski])
            var scKbd2Cands = iconNameCandidates("keyboard")
            for (var sk2i = 0; sk2i < scKbd2Cands.length; sk2i++) add(scKbd2Cands[sk2i])
            var scFallbackSvg = Theme.iconsPath.startsWith("file://") ? (Theme.iconsPath + "keyboard.svg") : ("file://" + Theme.iconsPath + "keyboard.svg")
            add(scFallbackSvg)
            return srcs
        }

        // 0. Metadata autoritativo de XDG (override estricto de ~/.local/share)
        var directMetaIcon = appIconName(null, classOrId)
        if (directMetaIcon) {
            var metaCands = iconNameCandidates(directMetaIcon)
            for (var m = 0; m < metaCands.length; m++) add(metaCands[m])
            if (srcs.length > 0) return srcs
        }

        // 1. Lookup directo por appId
        var appDirect = appById(classOrId)
        if (appDirect) {
            var dirIcon = appIconName(appDirect, classOrId)
            if (dirIcon) {
                var directCands = iconNameCandidates(dirIcon)
                for (var d = 0; d < directCands.length; d++) add(directCands[d])
            }
        }

        // 2. Buscar DesktopEntry matching
        var app = appByWindowClass(classOrId)
        if (app) {
            var scIcon = appIconName(app, classOrId)
            if (scIcon) {
                var appCands = iconNameCandidates(scIcon)
                for (var a = 0; a < appCands.length; a++) add(appCands[a])
            }
        }

        // 3. Variantes del nombre (YA VIENEN ORDENADAS por prioridad)
        var variants = _nameVariants(classOrId)
        for (var i = 0; i < variants.length; i++) {
            var variant = variants[i]

            var variantHasFile = false

            // file:// reales del índice fresco (IconResolver)
            if (typeof IconResolver !== "undefined") {
                var iconResCands = IconResolver.candidates(variant)
                for (var k = 0; k < iconResCands.length; k++) {
                    add(iconResCands[k])
                    variantHasFile = true
                }
            }

            // Fallbacks file:// heredados para cada variante
            var fileCands = iconFileCandidates(variant)
            for (var j = 0; j < fileCands.length; j++) {
                add(fileCands[j])
                variantHasFile = true
            }

            // image://icon como último recurso — solo si NO se encontró un file:// directo
            // en disco para esta variante, y si IconResolver lo confirma.
            if (!variantHasFile && typeof IconResolver !== "undefined" && IconResolver.ready) {
                if (IconResolver.hasIcon(variant)) {
                    add("image://icon/" + variant)
                }
                if (IconResolver.hasIcon(variant + "-symbolic")) {
                    add("image://icon/" + variant + "-symbolic")
                }
            }
        }

        // 4. Fallback final: primer token alfabético
        var tokens = classOrId.toLowerCase()
            .replace(/\*/g, "")
            .split(/[\s\-_.]+/)
            .filter(t => /^[a-z]/i.test(t) && !/^\d+$/.test(t) && t.length >= 3)
        if (tokens.length > 0) {
            var token = tokens[0]
            if (typeof IconResolver !== "undefined") {
                var tokenResCands = IconResolver.candidates(token)
                for (var tk = 0; tk < tokenResCands.length; tk++) {
                    add(tokenResCands[tk])
                }
            }
            if (typeof IconResolver !== "undefined" && IconResolver.ready && IconResolver.hasIcon(token)) {
                add("image://icon/" + token)
            }
        }

        return srcs
    }

    function search(query) {
        if (!query || query.trim() === "") return []
        var q = query.toLowerCase().trim()
        var tokens = q.split(/\s+/).filter(t => t.length > 0)
        var res = []
        var list = root.apps
        for (var i = 0; i < list.length; i++) {
            var app = list[i]
            var hay = app.name.toLowerCase()
            var meta = root.appMeta[app.id] || {}
            if (root.search_generic_name && meta.generic)
                hay += " " + meta.generic.toLowerCase()
            if (root.search_categories && meta.cats)
                hay += " " + meta.cats.join(" ").toLowerCase()
            if (root.search_keywords && meta.kw)
                hay += " " + meta.kw.join(" ").toLowerCase()
            if (tokens.every(t => hay.indexOf(t) !== -1))
                res.push(app)
        }
        res.sort((a, b) => {
            var ai = a.name.toLowerCase().indexOf(q)
            var bi = b.name.toLowerCase().indexOf(q)
            if (ai === 0 && bi !== 0) return -1
            if (bi === 0 && ai !== 0) return  1
            return a.name.toLowerCase().localeCompare(b.name.toLowerCase())
        })
        return res
    }

    // Hyprland 0.55+: el IPC evalúa el string como Lua → "return hl.dispatch(<arg>)".
    // exec_cmd("cmd") es el dispatcher correcto: pasa el string a sh -c, igual que
    // hacía exec en 0.54. La workspace rule [workspace N] no hace falta:
    // Hyprland abre ventanas en el workspace activo por defecto.
    function _luaExecDispatch(cmd) {
        // Escapar \ y " para que el string Lua double-quoted sea válido
        var escaped = cmd.replace(/\\/g, "\\\\").replace(/"/g, '\\"')
        return "hl.dsp.exec_cmd(\"" + escaped + "\")"
    }

    function _wrapUwsmShell(cmd) {
        if (!root.isUwsmSession) return cmd
        var esc = cmd.replace(/'/g, "'\\''")
        return "if command -v uwsm-app >/dev/null 2>&1 && uwsm check is-active >/dev/null 2>&1; then exec uwsm-app -a criperto-app -- /bin/sh -c '" + esc + "'; else " + cmd + "; fi"
    }

    function _doLaunchShell(cmd) {
        var finalCmd = _wrapUwsmShell(cmd)
        if (root.isHyprland) {
            Hyprland.dispatch(_luaExecDispatch(finalCmd))
        } else {
            Quickshell.execDetached(["setsid", "-f", "/bin/sh", "-c", finalCmd])
        }
    }

    function launchByCommand(cmd) {
        if (!cmd) return
        _doLaunchShell(cmd)
    }

    function launch(app) {
        if (!app) return

        if (app.isVirtual && typeof app.execute === "function") {
            markLaunching(app.id, app)
            app.execute()
            return
        }

        if (app.runInTerminal && root.terminalCmd === "") {
            if (typeof DependencyService !== "undefined") {
                DependencyService.require("kitty", "Terminal")
            } else {
                console.warn("[AppService] No se encontró emulador de terminal para ejecutar:", app.name || app.id)
            }
            return
        }

        markLaunching(app.id, app)

        if (root.isHyprland) {
            var fullCmd = ""
            if (app.runInTerminal && root.terminalCmd !== "") {
                var termParts = root.terminalCmd.trim().split(/\s+/).filter(p => p.length > 0)
                var combined = termParts.concat(app.command)
                fullCmd = combined.map(function(arg) {
                    return "'" + arg.replace(/'/g, "'\\''") + "'"
                }).join(" ")
            } else {
                fullCmd = app.command.map(function(arg) {
                    return "'" + arg.replace(/'/g, "'\\''") + "'"
                }).join(" ")
            }
            if (root.isUwsmSession) {
                fullCmd = "if command -v uwsm-app >/dev/null 2>&1 && uwsm check is-active >/dev/null 2>&1; then exec uwsm-app -- " + fullCmd + "; else exec " + fullCmd + "; fi"
            }
            Hyprland.dispatch(_luaExecDispatch(fullCmd))
        } else {
            if (app.runInTerminal && root.terminalCmd !== "") {
                var termParts = root.terminalCmd.trim().split(/\s+/).filter(p => p.length > 0)
                Quickshell.execDetached(["setsid", "-f"].concat(termParts).concat(app.command))
            } else {
                app.execute()
            }
        }
    }

    Component.onDestruction: {
        if (envDetect.running)          envDetect.running          = false
        if (terminalDetect.running)     terminalDetect.running     = false
        if (xdgFilterProc.running)      xdgFilterProc.running      = false
        if (bangIconFetchProc.running)  bangIconFetchProc.running  = false
    }
}