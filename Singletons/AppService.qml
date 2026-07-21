// AppService.qml — Singleton global para gestión de aplicaciones e iconos.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import ".."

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
        command: ["/bin/sh", "-c", `
pick() {
    case "$1" in
        kitty)   echo "kitty --" ;;
        wezterm) echo "wezterm start --" ;;
        foot)    echo "foot" ;;
        *)       echo "$1 -e" ;;
    esac
}
if [ -n "$TERMINAL" ] && command -v "$TERMINAL" >/dev/null 2>&1; then
    pick "$TERMINAL"; exit 0
fi
for t in kitty alacritty foot wezterm ghostty xterm; do
    command -v "$t" >/dev/null 2>&1 && pick "$t" && exit 0
done
        `]
        running: true
        stdout: SplitParser {
            onRead: (line) => {
                if (line.trim() !== "")
                    root.terminalCmd = line.trim()
            }
        }
    }

    property var xdgHiddenIds: ({})
    property var appActions: ({})
    property var appMeta: ({})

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
        command: ["python3", "-c", `
import os, sys, json
desktop = sys.argv[1] if len(sys.argv) > 1 else ""
desktops = [d.strip() for d in desktop.split(':') if d.strip()]

lang_env = os.environ.get('LANG', '')
langs_to_check = []
if lang_env:
    lang_full = lang_env.split('.')[0]
    lang_base = lang_full.split('_')[0]
    langs_to_check.append(lang_full)
    if lang_base != lang_full:
        langs_to_check.append(lang_base)

if not desktops:
    sys.exit(0)

xdg_data_home = os.environ.get('XDG_DATA_HOME') or os.path.expanduser('~/.local/share')
xdg_data_dirs = os.environ.get('XDG_DATA_DIRS') or '/usr/local/share:/usr/share'
data_roots = [xdg_data_home] + [d for d in xdg_data_dirs.split(':') if d]
for extra in ('/var/lib/flatpak/exports/share',
              os.path.expanduser('~/.local/share/flatpak/exports/share')):
    if extra not in data_roots:
        data_roots.append(extra)
dirs = []
for r in data_roots:
    p = os.path.join(r, 'applications')
    if p not in dirs:
        dirs.append(p)
seen = set()
for base_dir in dirs:
    if not os.path.isdir(base_dir):
        continue
    for fname in sorted(os.listdir(base_dir)):
        if not fname.endswith('.desktop'):
            continue
        if fname in seen:
            continue
        seen.add(fname)
        fpath = os.path.join(base_dir, fname)
        only_in = None
        not_in  = None
        actions_list = []
        entry_extra = {}
        try:
            with open(fpath, encoding='utf-8', errors='replace') as fh:
                in_entry = False
                in_action = None
                action_data = {}
                for raw in fh:
                    s = raw.strip()
                    if s.startswith('[Desktop Action '):
                        if in_action and ('Name' in action_data or any(k.startswith('Name[') for k in action_data)) and 'exec' in action_data:
                            actions_list.append(action_data)
                        in_action = s[16:-1].strip()
                        action_data = {'id': in_action}
                        in_entry = False
                        continue
                    elif s.startswith('['):
                        if in_action and ('Name' in action_data or any(k.startswith('Name[') for k in action_data)) and 'exec' in action_data:
                            actions_list.append(action_data)
                        in_action = None
                        in_entry = (s == '[Desktop Entry]')
                        continue
                    
                    if in_entry:
                        if s.startswith('OnlyShowIn='):
                            only_in = [x for x in s.split('=', 1)[1].split(';') if x]
                        elif s.startswith('NotShowIn='):
                            not_in  = [x for x in s.split('=', 1)[1].split(';') if x]
                        elif '=' in s:
                            k2, v2 = s.split('=', 1)
                            k2 = k2.strip()
                            if k2 in ('GenericName', 'Categories', 'Keywords') or \
                               k2.startswith('GenericName[') or k2.startswith('Keywords['):
                                entry_extra[k2] = v2.strip()
                    elif in_action:
                        if s.startswith('Name'):
                            if '=' in s:
                                k, v = s.split('=', 1)
                                action_data[k.strip()] = v.strip()
                        elif s.startswith('Exec='):
                            action_data['exec'] = s.split('=', 1)[1].strip()
                if in_action and ('Name' in action_data or any(k.startswith('Name[') for k in action_data)) and 'exec' in action_data:
                    actions_list.append(action_data)
        except Exception:
            continue

        for act in actions_list:
            best_name = act.get('Name', act['id'])
            for l in reversed(langs_to_check):
                lk = f'Name[{l}]'
                if lk in act:
                    best_name = act[lk]
            act['name'] = best_name

        generic = entry_extra.get('GenericName', '')
        for l in reversed(langs_to_check):
            lk = f'GenericName[{l}]'
            if lk in entry_extra:
                generic = entry_extra[lk]

        cats_raw = entry_extra.get('Categories', '')
        cats = [x for x in cats_raw.split(';') if x]

        kw_raw = entry_extra.get('Keywords', '')
        for l in reversed(langs_to_check):
            lk = f'Keywords[{l}]'
            if lk in entry_extra:
                kw_raw = entry_extra[lk]
        kw = [x for x in kw_raw.split(';') if x]

        app_id = fname[:-8]
        hide = False
        if only_in is not None and not any(x in desktops for x in only_in):
            hide = True
        if not_in is not None and any(x in desktops for x in not_in):
            hide = True

        out = {"id": app_id, "hide": hide, "actions": actions_list}
        if generic: out['generic'] = generic
        if cats:    out['cats'] = cats
        if kw:      out['kw'] = kw
        if hide or actions_list or generic or cats or kw:
            print(json.dumps(out))
`, root.currentDesktop]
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
                    if (data.generic || data.cats || data.kw) {
                        var m = {}
                        if (data.generic) m.generic = data.generic
                        if (data.cats)    m.cats    = data.cats
                        if (data.kw)      m.kw      = data.kw
                        xdgFilterProc._tmpMeta[data.id] = m
                    }
                } catch(e) {}
            }
        }
        onExited: {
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

        { header: I18n.t("config.applauncher.header_bangs"),
          key: "bangsJson",           type: "string",
          default: JSON.stringify([{name:"YouTube",prefix:"!yt",url:"https://www.youtube.com/results?search_query={query}",icon:""}]),
          label: "Bangs (JSON)",
          comment: I18n.t("config.applauncher.bangs_description") },
    ]

    property bool   search_generic_name: true
    property bool   search_categories:   false
    property bool   search_keywords:     false
    property string preview_position:    "right"
    property int    preview_width:       320
    property int    preview_height:      180
    property bool   show_shortcut_hint:  true
    property real   bgOpacity:           0.75
    property string bangsJson:           JSON.stringify([{name:"YouTube",prefix:"!yt",url:"https://www.youtube.com/results?search_query={query}",icon:""}])

    // ── Bangs: lista reactiva parseada desde bangsJson ─────────────────────────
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
        // Construir el comando con los valores actuales
        var cacheDir = root._bangsCacheDir
        var script = "import os,urllib.request; " +
            "os.makedirs('" + cacheDir + "', exist_ok=True); " +
            "p='" + item.path + "'; " +
            "(not os.path.exists(p)) and urllib.request.urlretrieve('https://www.google.com/s2/favicons?domain=" + item.domain + "&sz=64', p)"
        bangIconFetchProc.command = ["python3", "-c", script]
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

    // Descarga el favicon usando Python/urllib y lo guarda en caché
    // El comando se construye en _processNextBangIcon() para evitar bindings estáticos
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

    // ── CRUD de Bangs ──────────────────────────────────────────────────────────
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
        var uiActions = getActions(appId)
        if (!uiActions || actionIndex < 0 || actionIndex >= uiActions.length) return
        var uiAction = uiActions[actionIndex]
        if (!uiAction || !uiAction.id) return

        if (root.isHyprland) {
            if (uiAction.exec) {
                var cleanCmd = uiAction.exec.replace(/%[fFuUiIckK]/g, "").trim()
                if (cleanCmd) {
                    Hyprland.dispatch(_luaExecDispatch(cleanCmd))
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

        if (typeof IconResolver !== "undefined") {
            var cands = IconResolver.candidates(base)
            for (var i = 0; i < cands.length; i++)
                out.push(cands[i])
        }
        // Último recurso: provider QIconLoader. SIEMPRE lo probamos
        // para el nombre base, su versión en minúsculas y el último
        // segmento tras un punto. QIconLoader puede resolver nombres
        // que el índice fresco de IconResolver no detectó (herencia de
        // temas, theme aliases, nombres con case distinto, etc.).
        var bl = base.toLowerCase()
        var lastDot = bl.lastIndexOf(".")
        var lastSeg = (lastDot !== -1 && lastDot < bl.length - 1)
                     ? bl.substring(lastDot + 1) : ""
        out.push("image://icon/" + base)
        out.push("image://icon/" + base + "-symbolic")
        if (bl !== base) {
            out.push("image://icon/" + bl)
            out.push("image://icon/" + bl + "-symbolic")
        }
        if (lastSeg !== "" && lastSeg !== bl) {
            out.push("image://icon/" + lastSeg)
            out.push("image://icon/" + lastSeg + "-symbolic")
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

    function _buildAppList() {
        var all = DesktopEntries.applications.values
        var list = []
        var map  = ({})
        for (var i = 0; i < all.length; i++) {
            var app = all[i]
            if (app.noDisplay === true) continue
            var appId = (typeof app.id === "string") ? app.id : ""
            if (appId !== "" && root.xdgHiddenIds[appId]) continue
            list.push(app)
            if (appId !== "") map[appId] = app
        }
        list.sort((a, b) => (a.name || "").toLowerCase().localeCompare((b.name || "").toLowerCase()))
        root.apps   = list
        root.appMap = map
        root.ready  = true
        root.appsReady()
    }

    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() { xdgRefreshTimer.restart() }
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
        function onResolvedChanged() { root.appsReady() }
    }

    function appById(id) {
        return root.appMap[id] ?? null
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

    // ── PRIORIDAD 1: Nombre base limpio (sin versiones, sin sufijos) ──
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

    // ── PRIORIDAD 2: Primer segmento alfabético ──
    // "steam-12345" → "steam"
    // "app.zen_browser.zen" → "app"
    var segments = lower.replace(/\*/g, "").split(/[-_.\s]+/)
    for (var seg of segments) {
        if (/^[a-z]/i.test(seg) && !/^\d+$/.test(seg) && seg.length >= 2) {
            addBoth(seg)
            break  // solo el primero
        }
    }

    // ── PRIORIDAD 3: Nombre original (si es válido) ──
    addBoth(lower)
    // Case original también: el FS es case-sensitive y algunas claves
    // del índice están en lowercase tras stripping. Cubre nombres como
    // "org.gnome.Nautilus" → el FS tiene exactamente ese case.
    if (name !== lower) addBoth(name)

    // ── PRIORIDAD 4: Variantes con espacios convertidos ──
    if (/\s/.test(lower)) {
        var noSp = lower.replace(/\*/g, "").replace(/\s+/g, "-")
        addBoth(noSp)
        addBoth(lower.replace(/\*/g, "").replace(/\s+/g, "_"))
    }

    // ── PRIORIDAD 5: Segmentos RDNS (último segmento primero) ──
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

    // ── PRIORIDAD 6: Solo letras (fallback extremo) ──
    var lettersOnly = sanitized.replace(/[^a-z]/gi, "")
    if (lettersOnly && lettersOnly.length >= 3 && !seen[lettersOnly]) {
        addBoth(lettersOnly)
    }

    return out
}

    function appByWindowClass(cls) {
        if (!cls) return null
        var clsLower = cls.toLowerCase()

        // 1. Intento de coincidencia exacta por startupClass (estándar XDG)
        for (var i = 0; i < root.apps.length; i++) {
            var app = root.apps[i]
            if (app.startupClass && app.startupClass.toLowerCase() === clsLower)
                return app
        }

        // 2. Coincidencia por variantes principales contra appId, name, o startupClass
        var variants = _nameVariants(cls)
        for (var v = 0; v < variants.length; v++) {
            var q = variants[v]
            if (q in root.appMap) return root.appMap[q]
            for (var i = 0; i < root.apps.length; i++) {
                var app = root.apps[i]
                var appId = (typeof app.id === "string") ? app.id.toLowerCase() : ""
                if (appId === q) return app
                if ((app.name || "").toLowerCase() === q) return app
                if (app.startupClass && app.startupClass.toLowerCase() === q) return app
            }
        }

        // 3. Coincidencia difusa/contención limpia para Flatpaks y scripts wrapping (ej. "modrinth-app-wrapped" -> "com.modrinth.ModrinthApp")
        var clsClean = clsLower.replace(/[-_.]/g, "")
        for (var i2 = 0; i2 < root.apps.length; i2++) {
            var app2 = root.apps[i2]
            var appId2 = (typeof app2.id === "string") ? app2.id.toLowerCase() : ""
            var scLower = app2.startupClass ? app2.startupClass.toLowerCase() : ""
            
            // Limpiar nombres para comparación robusta de subcadenas
            var appIdClean = appId2.replace(/[-_.]/g, "")
            var scClean = scLower.replace(/[-_.]/g, "")
            
            if (appIdClean.length >= 4) {
                if (appIdClean.indexOf(clsClean) !== -1 || clsClean.indexOf(appIdClean) !== -1)
                    return app2
            }
            
            if (scClean.length >= 4) {
                if (scClean.indexOf(clsClean) !== -1 || clsClean.indexOf(scClean) !== -1)
                    return app2
            }
        }

        // 4. Coincidencias parciales de variantes históricas/ad-hoc
        for (var v2 = 0; v2 < variants.length; v2++) {
            var q2 = variants[v2]
            if (q2.length < 4) continue
            var q2Clean = q2.replace(/[-_.]/g, "")
            
            for (var i3 = 0; i3 < root.apps.length; i3++) {
                var app3 = root.apps[i3]
                var appId3 = (typeof app3.id === "string") ? app3.id.toLowerCase() : ""
                if (!appId3 || appId3.length < 4) continue
                
                if (q2.startsWith(appId3)) {
                    var rest = q2.substring(appId3.length)
                    if (rest === "" || rest[0] === "-" || rest[0] === "_" || rest[0] === ".")
                        return app3
                }
                
                if (appId3.indexOf(".") >= 0 && appId3.endsWith("." + q2))
                    return app3
                
                var appIdClean3 = appId3.replace(/[-_.]/g, "")
                if (appIdClean3.indexOf(q2Clean) !== -1 || q2Clean.indexOf(appIdClean3) !== -1)
                    return app3
            }
        }

        return null
    }

    function iconCandidates(classOrId) {
        if (!classOrId) return []
        var srcs = []
        var seen = ({})
        function add(url) {
            if (url && !seen[url]) { seen[url] = true; srcs.push(url) }
        }

        // 1. Lookup directo por appId
        var appDirect = appById(classOrId)
        if (appDirect && appDirect.icon) {
            var directCands = iconNameCandidates(appDirect.icon)
            for (var d = 0; d < directCands.length; d++) add(directCands[d])
        }

        // 2. Buscar DesktopEntry matching
        var app = appByWindowClass(classOrId)
        if (app && app.icon) {
            var appCands = iconNameCandidates(app.icon)
            for (var a = 0; a < appCands.length; a++) add(appCands[a])
        }

        // 3. Variantes del nombre (YA VIENEN ORDENADAS por prioridad)
        var variants = _nameVariants(classOrId)
        for (var i = 0; i < variants.length; i++) {
            var variant = variants[i]

            // file:// reales del índice fresco (IconResolver)
            if (typeof IconResolver !== "undefined") {
                var iconResCands = IconResolver.candidates(variant)
                for (var k = 0; k < iconResCands.length; k++) {
                    add(iconResCands[k])
                }
            }

            // Fallbacks file:// heredados para cada variante
            var fileCands = iconFileCandidates(variant)
            for (var j = 0; j < fileCands.length; j++) {
                add(fileCands[j])
            }

            // image://icon como último recurso - SIEMPRE se prueba para
            // cada variante. QIconLoader puede resolver herencia de temas
            // o nombres con case distinto que el índice no detectó.
            add("image://icon/" + variant)
            add("image://icon/" + variant + "-symbolic")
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
            add("image://icon/" + token)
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

    Process {
        id: termLaunchProc
        command: []
        running: false
    }

    Process {
        id: shellFallbackProc
        property string appCmd: ""
        command: ["setsid", "-f", "/bin/sh", "-c", appCmd]
        running: false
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

    function _doLaunchShell(cmd) {
        if (root.isHyprland) {
            Hyprland.dispatch(_luaExecDispatch(cmd))
        } else {
            shellFallbackProc.appCmd = cmd
            shellFallbackProc.running = false
            shellFallbackProc.running = true
        }
    }

    function launchByCommand(cmd) {
        if (!cmd) return
        _doLaunchShell(cmd)
    }

    function launch(app) {
        if (!app) return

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
            Hyprland.dispatch(_luaExecDispatch(fullCmd))
        } else {
            if (app.runInTerminal && root.terminalCmd !== "") {
                var termParts = root.terminalCmd.trim().split(/\s+/).filter(p => p.length > 0)
                termLaunchProc.command = ["setsid", "-f"].concat(termParts).concat(app.command)
                termLaunchProc.running = false
                termLaunchProc.running = true
            } else {
                app.execute()
            }
        }
    }
}