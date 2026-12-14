// IconThemeState.qml — estado + acciones del módulo "Iconos" de la Config App.
// Escanea temas APP/CURSOR, lee gsettings/env.lua, resuelve iconos/cursores
// (via qs-helper) y persiste la selección en config/icontheme.conf.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0
Singleton {
    id: root

    // Schema persistencia
    readonly property var schema: [
        { header: I18n.t("config.icontheme.header_icons"),
          key: "appTheme", type: "string", default: "",
          label: I18n.t("config.icontheme.app_theme"),
          comment: I18n.t("config.icontheme.app_theme_comment") },
        { header: I18n.t("config.icontheme.header_cursor"),
          key: "cursorTheme", type: "string", default: "",
          label: I18n.t("config.icontheme.cursor_theme"),
          comment: I18n.t("config.icontheme.cursor_theme_comment") },
        { key: "cursorSize", type: "int", min: 8, max: 96, default: 24,
          label: I18n.t("config.icontheme.cursor_size"),
          comment: I18n.t("config.icontheme.cursor_size_comment") },
    ]

    property string appTheme: ""
    property string cursorTheme: ""
    property int    cursorSize: 24

    property var appThemes: []      // [{ name, displayName }]
    property var cursorThemes: []   // [{ name, displayName }]

    // Mapa iconName → path absoluto del icono de app previsualized.
    property var resolvedIcons: ({})
    // Mapa cursorName → path de PNG extraído de cursor X11.
    property var resolvedCursors: ({})

    property string _previewedAppTheme: ""
    property string _previewedCursorTheme: ""
    property bool busyResolving: false
    property bool _destroyed: false
    property bool busyApplying: false

    // Lista de apps a previsualizar (tab 0).
    readonly property var previewApps: [
        "firefox", "code", "spotify", "gimp",
        "telegram-desktop", "discord", "thunderbird", "vlc",
        "blender", "org.gnome.Nautilus", "kitty", "system-settings"
    ]

    // Lista de cursores a previsualizar (tab 1).
    readonly property var previewCursors: [
        "default", "pointer", "text", "wait",
        "crosshair", "move", "not-allowed", "help",
        "progress", "nwse-resize", "ns-resize", "ew-resize"
    ]

    readonly property string shellRoot:
        Quickshell.shellDir.toString().replace("file://", "")
    readonly property string configPath:
        (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/cripertoshell/icontheme.conf"
    readonly property string resolveIconScript: shellRoot + "/scripts/runtime/resolve-icons.sh"
    readonly property string applyIconScript:   shellRoot + "/scripts/settings/apply-icon-theme.sh"
    readonly property string applyCursorScript: shellRoot + "/scripts/settings/apply-cursor-theme.sh"
    readonly property string xdgConfigHome:
        Quickshell.env("XDG_CONFIG_HOME") || ((Quickshell.env("HOME") ?? "") + "/.config")
    readonly property string envLuaPath: xdgConfigHome + "/hypr/defaults/env.lua"
    readonly property string envLocalLuaPath: xdgConfigHome + "/hypr/local/env.local.lua"

    ConfigBinder { target: root; configName: "icontheme" }

    property bool _initialized: false
    function ensureLoaded() {
        if (_initialized) return;
        _initialized = true;
        scanProc.running = true;
        readIconProc.running = true;
    }

    Connections {
        target: ConfigAppState
        function onActiveModuleIdChanged() {
            if (ConfigAppState.visible && ConfigAppState.activeModuleId === "icontheme") {
                root.ensureLoaded();
            }
        }
        function onVisibleChanged() {
            if (ConfigAppState.visible && ConfigAppState.activeModuleId === "icontheme") {
                root.ensureLoaded();
            }
        }
    }

    Process {
        id: scanProc
        running: false
        command: ["/bin/bash", "-c",
            "for D in /usr/share/icons $HOME/.local/share/icons $HOME/.icons; do " +
            "  [ -d \"$D\" ] || continue; " +
            "  for T in \"$D\"/*/; do " +
            "    [ -d \"$T\" ] || continue; " +
            "    name=$(basename \"$T\"); " +
            "    if [ -d \"$T/cursors\" ]; then echo \"CURSOR $name\"; fi; " +
            "    if [ -f \"$T/index.theme\" ] && " +
            "       [ -n \"$(find \"$T\" -maxdepth 3 -type d -name apps -print -quit 2>/dev/null)\" ]; then " +
            "      echo \"APP $name\"; " +
            "    fi; " +
            "  done; " +
            "done | sort -u"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                var apps = ({})
                var curs = ({})
                var lines = text.split("\n")
                for (var i = 0; i < lines.length; i++) {
                    var ln = lines[i].trim()
                    if (ln === "") continue
                    var sp = ln.indexOf(" ")
                    if (sp <= 0) continue
                    var tag = ln.substring(0, sp)
                    var nm  = ln.substring(sp + 1)
                    if (tag === "APP")    apps[nm] = true
                    if (tag === "CURSOR") curs[nm] = true
                }
                var a = []
                for (var k in apps) a.push({ name: k, displayName: k })
                a.sort(function(x, y){ return x.name.localeCompare(y.name) })
                var c = []
                for (var k2 in curs) c.push({ name: k2, displayName: k2 })
                c.sort(function(x, y){ return x.name.localeCompare(y.name) })
                root.appThemes = a
                root.cursorThemes = c
            }
        }
    }

    function rescan() { scanProc.running = false; scanProc.running = true }

    // Lectura del estado actual del sistema
    Process {
        id: readIconProc
        running: false
        command: ["/bin/sh", "-c",
            "printf 'ICON=%s\\n' \"$(gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null | tr -d \"'\")\"; " +
            "printf 'CTHEME=%s\\n' \"$(gsettings get org.gnome.desktop.interface cursor-theme 2>/dev/null | tr -d \"'\")\"; " +
            "printf 'CSIZE=%s\\n' \"$(gsettings get org.gnome.desktop.interface cursor-size 2>/dev/null | tr -d \"'\")\""]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = text.split("\n")
                for (var i = 0; i < lines.length; i++) {
                    var ln = lines[i].trim()
                    if (ln.indexOf("ICON=") === 0) {
                        var v = ln.substring(5).trim()
                        if (v !== "" && v !== "''" && root.appTheme === "") root.appTheme = v
                    } else if (ln.indexOf("CTHEME=") === 0) {
                        var ct = ln.substring(7).trim()
                        if (ct !== "" && ct !== "''" && root.cursorTheme === "") root.cursorTheme = ct
                    } else if (ln.indexOf("CSIZE=") === 0) {
                        var cs = parseInt(ln.substring(6).trim(), 10)
                        if (!isNaN(cs) && cs > 0 && root.cursorSize === 24) root.cursorSize = cs
                    }
                }
            }
        }
    }

    FileView {
        id: envLuaView
        path: root.envLuaPath
        preload: true
        watchChanges: true
        printErrors: false
        onLoaded: root._syncEnvLua()
        onFileChanged: reload()
    }

    FileView {
        id: envLocalLuaView
        path: root.envLocalLuaPath
        preload: true
        watchChanges: true
        printErrors: false
        onLoaded: root._syncEnvLua()
        onLoadFailed: root._syncEnvLua()
        onFileChanged: reload()
    }

    function _syncEnvLua() {
        var baseTxt = envLuaView.text() || ""
        var localTxt = envLocalLuaView.text() || ""
        if (baseTxt) _parseEnvLua(baseTxt, false)
        if (localTxt) _parseEnvLua(localTxt, true)
    }

    function _parseEnvLua(src, isLocal) {
        if (!src) return
        var mT = src.match(/^[ \t]*hl\.env\("XCURSOR_THEME"\s*,\s*"([^"]*)"\)/m)
        var mS = src.match(/^[ \t]*hl\.env\("XCURSOR_SIZE"\s*,\s*"([^"]*)"\)/m)
        if (mT && (isLocal || root.cursorTheme === "")) root.cursorTheme = mT[1]
        if (mS) {
            var n = parseInt(mS[1], 10)
            if (!isNaN(n) && (isLocal || root.cursorSize === 24)) root.cursorSize = n
        }
    }

    // Resolución de iconos de apps (via resolve-icons.sh)
    function loadPreviewFor(themeName) {
        if (!themeName) return
        if (themeName === _previewedAppTheme && Object.keys(resolvedIcons).length > 0) return
        _previewedAppTheme = themeName
        busyResolving = true
        var args = ["/bin/bash", resolveIconScript, themeName].concat(previewApps)
        resolveProc.command = args
        resolveProc.running = false
        resolveProc.running = true
    }

    Process {
        id: resolveProc
        onExited: {
            if (root._destroyed) return
            root.busyResolving = false
        }
        stdout: StdioCollector {
            onStreamFinished: {
                if (root._destroyed) return
                var map = ({})
                var lines = text.split("\n")
                for (var i = 0; i < lines.length; i++) {
                    var ln = lines[i]
                    if (!ln) continue
                    var bar = ln.indexOf("|")
                    if (bar <= 0) continue
                    map[ln.substring(0, bar)] = ln.substring(bar + 1)
                }
                root.resolvedIcons = map
                root.busyResolving = false
            }
        }
    }

    // Extracción de previews de cursores via qs-helper
    function loadCursorPreviewFor(themeName) {
        if (!themeName) return
        if (themeName === _previewedCursorTheme && Object.keys(resolvedCursors).length > 0) return
        _previewedCursorTheme = themeName
        busyResolving = true
        var args = [ConfigIO.qsHelperBin, "cursors", themeName].concat(previewCursors)
        cursorResolveProc.command = args
        cursorResolveProc.running = false
        cursorResolveProc.running = true
    }

    Process {
        id: cursorResolveProc
        onExited: {
            if (root._destroyed) return
            root.busyResolving = false
        }
        stdout: StdioCollector {
            onStreamFinished: {
                if (root._destroyed) return
                var map = ({})
                var lines = text.split("\n")
                for (var i = 0; i < lines.length; i++) {
                    var ln = lines[i]
                    if (!ln) continue
                    var bar = ln.indexOf("|")
                    if (bar <= 0) continue
                    map[ln.substring(0, bar)] = ln.substring(bar + 1)
                }
                root.resolvedCursors = map
                root.busyResolving = false
            }
        }
    }

    // Aplicar tema / cursor
    function applyApp(themeName) {
        if (!themeName) return
        busyApplying = true
        applyIconProc.command = ["/bin/bash", applyIconScript, themeName]
        applyIconProc.running = false
        applyIconProc.running = true
    }

    function applyCursor(themeName, size) {
        if (!themeName) return
        busyApplying = true
        applyCursorProc.command = ["/bin/bash", applyCursorScript, themeName, String(size)]
        applyCursorProc.running = false
        applyCursorProc.running = true
    }

    Process {
        id: applyIconProc
        stdout: StdioCollector { onStreamFinished: {} }
        onExited: {
            if (root._destroyed) return
            root.busyApplying = false
            readIconProc.running = false
            readIconProc.running = true
            // Recargar caché de iconos en AppLauncher
            if (typeof IconResolver !== "undefined") IconResolver.startSearch(false, true)
        }
    }

    Process {
        id: applyCursorProc
        stdout: StdioCollector { onStreamFinished: {} }
        onExited: {
            if (root._destroyed) return
            root.busyApplying = false
        }
    }

    Component.onDestruction: {
        _destroyed = true
        if (scanProc.running)          scanProc.running          = false
        if (readIconProc.running)      readIconProc.running      = false
        if (resolveProc.running)       resolveProc.running       = false
        if (cursorResolveProc.running) cursorResolveProc.running = false
        if (applyIconProc.running)     applyIconProc.running     = false
        if (applyCursorProc.running)   applyCursorProc.running   = false
    }
}
