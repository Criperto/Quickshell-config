import "."
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

// WelcomeAppsPage.qml — Paso 4: selección e instalación de aplicaciones por categoría (Navegadores, Exploradores de archivos y Terminales).
Item {
    id: page

    property bool testMode: false
    property string selectedBrowserPkg: ""
    property string selectedFileManagerPkg: ""
    property bool fileManagerUserSelected: false
    property string selectedTerminalPkg: ""
    property bool terminalUserSelected: false
    property string installingPkg: ""
    property bool applyingDefaults: false
    property string defaultBrowserDesktop: ""
    property string defaultFileManagerDesktop: ""
    property string defaultTerminalPkg: ""
    property string errorText: ""
    property var browsersList: []
    property var fileManagersList: []
    property var terminalsList: []
    property var _pkgMetaMap: ({})
    property var _initialInstalledMap: ({})
    property bool _catalogLoaded: false
    property var _installBatches: []
    property var _pendingRefreshPkgs: []

    readonly property var browserPackages: [
        "firefox",
        "zen-browser-bin",
        "brave-bin",
        "librewolf",
        "chromium",
        "vivaldi",
        "helium-browser-bin",
        "floorp-bin",
        "falkon",
        "firefox-pure"
    ]

    readonly property var fileManagerPackages: [
        "nautilus",
        "dolphin",
        "thunar",
        "pcmanfm",
        "pcmanfm-qt",
        "nemo",
        "yazi",
        "lf",
        "ranger"
    ]

    readonly property var terminalPackages: [
        "kitty",
        "foot",
        "wezterm",
        "alacritty",
        "ghostty"
    ]

    readonly property var companionPackages: [
        "gvfs",
        "tumbler",
        "xdg-desktop-portal-gtk",
        "xdg-desktop-portal-kde",
        "xdg-desktop-portal-termfilechooser"
    ]

    readonly property var fileManagerMeta: ({
        "nautilus":   { companions: ["xdg-desktop-portal-gtk"], portal: "gtk", desktopId: "org.gnome.Nautilus.desktop", launchCmd: "nautilus --new-window", terminal: false },
        "dolphin":    { companions: ["xdg-desktop-portal-kde"], portal: "kde", desktopId: "org.kde.dolphin.desktop", launchCmd: "dolphin", terminal: false },
        "thunar":     { companions: ["gvfs", "tumbler", "xdg-desktop-portal-gtk"], portal: "gtk", desktopId: "thunar.desktop", launchCmd: "thunar", terminal: false },
        "pcmanfm":    { companions: ["gvfs", "xdg-desktop-portal-gtk"], portal: "gtk", desktopId: "pcmanfm.desktop", launchCmd: "pcmanfm", terminal: false },
        "pcmanfm-qt": { companions: ["gvfs", "xdg-desktop-portal-gtk"], portal: "gtk", desktopId: "pcmanfm-qt.desktop", launchCmd: "pcmanfm-qt", terminal: false },
        "nemo":       { companions: ["gvfs", "xdg-desktop-portal-gtk"], portal: "gtk", desktopId: "nemo.desktop", launchCmd: "nemo", terminal: false },
        "yazi":       { companions: ["xdg-desktop-portal-termfilechooser"], portal: "termfilechooser", desktopId: "yazi.desktop", terminal: true },
        "lf":         { companions: ["xdg-desktop-portal-termfilechooser"], portal: "termfilechooser", desktopId: "lf.desktop", terminal: true },
        "ranger":     { companions: ["xdg-desktop-portal-termfilechooser"], portal: "termfilechooser", desktopId: "ranger.desktop", terminal: true }
    })

    readonly property var terminalMeta: ({
        "kitty":     { bin: "kitty",     execPrefix: "kitty -e",          desktopId: "kitty.desktop",                  appId: "kitty",                  termfilechooserCmd: "kitty --class termfilechooser --title termfilechooser" },
        "foot":      { bin: "foot",      execPrefix: "foot",              desktopId: "foot.desktop",                   appId: "foot",                   termfilechooserCmd: "foot --app-id=termfilechooser --title=termfilechooser" },
        "wezterm":   { bin: "wezterm",   execPrefix: "wezterm start --",  desktopId: "org.wezfurlong.wezterm.desktop", appId: "org.wezfurlong.wezterm", termfilechooserCmd: "wezterm start --class termfilechooser --" },
        "alacritty": { bin: "alacritty", execPrefix: "alacritty -e",      desktopId: "Alacritty.desktop",              appId: "Alacritty",              termfilechooserCmd: "alacritty --class termfilechooser --title termfilechooser -e" },
        "ghostty":   { bin: "ghostty",   execPrefix: "ghostty -e",        desktopId: "com.mitchellh.ghostty.desktop",  appId: "com.mitchellh.ghostty",  termfilechooserCmd: "ghostty --title=termfilechooser -e" }
    })

    readonly property bool isInstalling: installingPkg !== "" || applyingDefaults
    readonly property var selectedBrowserItem: _findInList(browsersList, selectedBrowserPkg)
    readonly property var selectedFileManagerItem: _findInList(fileManagersList, selectedFileManagerPkg)
    readonly property var selectedTerminalItem: _findInList(terminalsList, selectedTerminalPkg)
    readonly property bool hasPendingInstall: _collectMissingPackages().length > 0

    signal completed()

    function _findInList(list, pkgName) {
        if (!pkgName || !list) return null
        for (var i = 0; i < list.length; i++) {
            if (list[i] && list[i].pkg === pkgName) return list[i]
        }
        return null
    }

    function _displayNameFor(entry, isFileManager) {
        if (!entry) return ""
        var raw = entry.name || entry.pkg || ""
        if (isFileManager) {
            if (entry.pkg === "nautilus" && (raw === "Archivos" || raw === "Files")) return "Nautilus"
            if (entry.pkg === "nemo" && (raw === "Archivos" || raw === "Files")) return "Nemo"
        }
        return raw
    }

    function _normalizeTerminalPkg(raw) {
        var s = (raw || "").trim().toLowerCase().replace(/\.desktop$/i, "")
        if (!s) return ""
        if (s.indexOf("kitty") !== -1) return "kitty"
        if (s.indexOf("foot") !== -1) return "foot"
        if (s.indexOf("wezterm") !== -1) return "wezterm"
        if (s.indexOf("alacritty") !== -1) return "alacritty"
        if (s.indexOf("ghostty") !== -1) return "ghostty"
        return ""
    }

    function _selectDefaultWithFallback(list, matchFn, fallbackPkg) {
        var firstInstalled = ""
        var hasFallback = false
        for (var i = 0; i < list.length; i++) {
            var item = list[i]
            if (!item || !item.installed) continue
            if (firstInstalled === "") firstInstalled = item.pkg
            if (fallbackPkg && item.pkg === fallbackPkg) hasFallback = true
            if (matchFn(item)) return item.pkg
        }
        if (hasFallback) return fallbackPkg
        return firstInstalled
    }

    function _applyInitialSelections() {
        // 1. Navegador inicial
        if (page.selectedBrowserPkg === "") {
            var defB = (page.defaultBrowserDesktop || "").toLowerCase()
            page.selectedBrowserPkg = _selectDefaultWithFallback(page.browsersList, function(b) {
                return defB !== "" && b.desktopId && b.desktopId.toLowerCase() === defB
            }, "")
        }

        // 2. Explorador de archivos inicial (respeta xdg inode/directory, fallback Nautilus si está instalado)
        if (page.selectedFileManagerPkg === "") {
            var defF = (page.defaultFileManagerDesktop || "").toLowerCase()
            page.selectedFileManagerPkg = _selectDefaultWithFallback(page.fileManagersList, function(f) {
                var fDesk = (f.desktopId || (page.fileManagerMeta[f.pkg] ? page.fileManagerMeta[f.pkg].desktopId : "")).toLowerCase()
                return defF !== "" && fDesk === defF
            }, "nautilus")
        }

        // 3. Terminal inicial (respeta env/atajo del sistema, fallback kitty si está instalada)
        if (page.selectedTerminalPkg === "") {
            var defT = (page.defaultTerminalPkg || "").toLowerCase()
            page.selectedTerminalPkg = _selectDefaultWithFallback(page.terminalsList, function(t) {
                return defT !== "" && t.pkg.toLowerCase() === defT
            }, "kitty")
        }
    }

    function _shouldApplyFileManager() {
        var fm = page.selectedFileManagerItem
        if (!fm) return false
        if (page.fileManagerUserSelected) return true
        var fmDesk = page._resolveFileManagerDesktop(fm).toLowerCase()
        var defF = (page.defaultFileManagerDesktop || "").toLowerCase()
        if (defF === "" || defF !== fmDesk) return true
        return false
    }

    function _shouldApplyTerminal() {
        var term = page.selectedTerminalItem
        if (!term) return false
        if (page.terminalUserSelected) return true
        var defT = (page.defaultTerminalPkg || "").toLowerCase()
        if (defT === "" || defT !== term.pkg.toLowerCase()) return true
        return false
    }

    function _collectMissingPackages() {
        var out = []
        var seen = {}
        function pushPkg(pkgName, ownerPkg) {
            if (!pkgName || seen[pkgName]) return
            var meta = page._pkgMetaMap[pkgName]
            if (meta && meta.installed) return
            seen[pkgName] = true
            out.push({
                pkg: pkgName,
                repoType: (meta && meta.repoType) ? meta.repoType : "pacman",
                ownerPkg: ownerPkg || pkgName
            })
        }

        var b = page.selectedBrowserItem
        if (b && !b.installed) {
            pushPkg(b.pkg, b.pkg)
        }

        var fm = page.selectedFileManagerItem
        if (fm && (!fm.installed || page._shouldApplyFileManager())) {
            if (!fm.installed) pushPkg(fm.pkg, fm.pkg)
            var fmSpec = page.fileManagerMeta[fm.pkg]
            if (fmSpec && fmSpec.companions) {
                for (var i = 0; i < fmSpec.companions.length; i++) {
                    pushPkg(fmSpec.companions[i], fm.pkg)
                }
            }
        }

        var term = page.selectedTerminalItem
        if (term && !term.installed) {
            pushPkg(term.pkg, term.pkg)
        }
        return out
    }

    function _resolveBrowserDesktop(item) {
        if (!item) return ""
        var desk = (item.desktopId || "").trim()
        if (desk === "") {
            var base = item.pkg.replace(/-bin$/, "").replace(/-pure$/, "")
            desk = base + ".desktop"
        } else if (!desk.endsWith(".desktop")) {
            desk = desk + ".desktop"
        }
        return desk
    }

    function _resolveFileManagerDesktop(item) {
        if (!item) return ""
        var spec = page.fileManagerMeta[item.pkg]
        var desk = (item.desktopId || (spec ? spec.desktopId : "") || (item.pkg + ".desktop")).trim()
        if (!desk.endsWith(".desktop")) desk += ".desktop"
        return desk
    }

    function _applyAllDefaultsAndFinish() {
        var b = page.selectedBrowserItem
        var bDesk = ""
        var bAppId = ""
        if (b) {
            bDesk = page._resolveBrowserDesktop(b)
            bAppId = bDesk.replace(/\.desktop$/i, "")
        }

        var fm = page.selectedFileManagerItem
        var applyFm = !!(fm && page._shouldApplyFileManager())
        var fmDesk = ""
        var fmAppId = ""
        var portalBackend = "gtk"
        var isTerm = false
        var replaceCsv = ""
        var termExec = ""
        var termName = ""
        var fmCmd = ""

        var termItem = page.selectedTerminalItem
        var activeTermSpec = (termItem && page.terminalMeta[termItem.pkg]) ? page.terminalMeta[termItem.pkg] : page.terminalMeta["kitty"]
        var applyTerm = !!(termItem && page._shouldApplyTerminal())
        var tBin = activeTermSpec.bin
        var tExecPrefix = activeTermSpec.execPrefix
        var tDesk = (termItem && termItem.desktopId) ? termItem.desktopId : activeTermSpec.desktopId
        if (!tDesk.endsWith(".desktop")) tDesk += ".desktop"
        var tAppId = activeTermSpec.appId || tDesk.replace(/\.desktop$/i, "")
        var tTfcCmd = activeTermSpec.termfilechooserCmd || (tBin + " --class termfilechooser --title termfilechooser")
        var termReplaceIds = []
        for (var tk in page.terminalMeta) {
            termReplaceIds.push(page.terminalMeta[tk].appId)
        }
        var tReplaceCsv = termReplaceIds.join(",")

        if (applyFm) {
            var fmSpec = page.fileManagerMeta[fm.pkg] || {}
            fmDesk = page._resolveFileManagerDesktop(fm)
            fmAppId = fmDesk.replace(/\.desktop$/i, "")
            portalBackend = fmSpec.portal || "gtk"
            isTerm = !!fmSpec.terminal
            var replaceIds = []
            for (var k in page.fileManagerMeta) {
                var d = page.fileManagerMeta[k].desktopId || (k + ".desktop")
                replaceIds.push(d.replace(/\.desktop$/i, ""))
            }
            replaceCsv = replaceIds.join(",")
            termExec = fm.pkg
            termName = page._displayNameFor(fm, true)
            fmCmd = isTerm ? (tExecPrefix + " " + fm.pkg) : (fmSpec.launchCmd || fm.pkg)
        }

        if (page.testMode) {
            if (bDesk !== "") console.log("[Welcome TEST] Browser MIME ->", bDesk, "| pinDockApp ->", bAppId)
            if (applyFm) console.log("[Welcome TEST] FileManager MIME ->", fmDesk, "| cmd:", fmCmd, "| portal ->", portalBackend, "| replaceOrPinDockApp:", replaceCsv, "->", fmAppId)
            if (applyTerm) console.log("[Welcome TEST] Terminal ->", termItem.pkg, "| bin:", tBin, "| desktop:", tDesk, "| replaceOrPinDockApp:", tReplaceCsv, "->", tAppId)
            page.completed()
            return
        }

        if (bDesk === "" && !applyFm && !applyTerm) {
            page.completed()
            return
        }

        page.applyingDefaults = true
        var script =
            "set_mime_file() { " +
            "  F=\"$1\"; M=\"$2\"; D=\"$3\"; " +
            "  mkdir -p \"$(dirname \"$F\")\"; [ -f \"$F\" ] || printf '[Default Applications]\\n' > \"$F\"; " +
            "  awk -v m=\"$M\" -v d=\"$D\" '" +
            "    BEGIN { p=m \"=\"; in_def=0; added=0; found=0 } " +
            "    { " +
            "      if ($0 ~ /^\\[Default Applications\\]/) { in_def=1; found=1; print; next } " +
            "      if ($0 ~ /^\\[/) { if (in_def && !added) { print p d; added=1 } in_def=0; print; next } " +
            "      if (in_def && index($0, p)==1) { if (!added) { print p d; added=1 } next } " +
            "      print " +
            "    } " +
            "    END { if (!found) print \"\\n[Default Applications]\"; if (!added) print p d } " +
            "  ' \"$F\" > \"$F.tmp.$$\" && mv \"$F.tmp.$$\" \"$F\"; " +
            "}; " +
            "set_mime_all() { " +
            "  M=\"$1\"; D=\"$2\"; " +
            "  CFG=\"${XDG_CONFIG_HOME:-$HOME/.config}\"; " +
            "  DATA=\"${XDG_DATA_HOME:-$HOME/.local/share}\"; " +
            "  xdg-mime default \"$D\" \"$M\" >/dev/null 2>&1 || true; " +
            "  gio mime \"$M\" \"$D\" >/dev/null 2>&1 || true; " +
            "  set_mime_file \"$CFG/mimeapps.list\" \"$M\" \"$D\"; " +
            "  [ -f \"$CFG/hyprland-mimeapps.list\" ] && set_mime_file \"$CFG/hyprland-mimeapps.list\" \"$M\" \"$D\"; " +
            "  [ -f \"$DATA/applications/mimeapps.list\" ] && set_mime_file \"$DATA/applications/mimeapps.list\" \"$M\" \"$D\"; " +
            "}; " +
            "set_kb_shortcut() { " +
            "  KEY_NAME=\"$1\"; NEW_CMD=\"$2\"; " +
            "  HYPR=\"$CFG/hypr\"; LOCAL=\"$HYPR/local\"; mkdir -p \"$LOCAL\"; " +
            "  KB_BASE=\"$HYPR/defaults/keybinduser.lua\"; KB_LOCAL=\"$LOCAL/keybinduser.local.lua\"; " +
            "  if [ -f \"$KB_LOCAL\" ] || [ -f \"$KB_BASE\" ]; then " +
            "    [ -f \"$KB_LOCAL\" ] || cp -f \"$KB_BASE\" \"$KB_LOCAL\"; " +
            "    awk -v kn=\"$KEY_NAME\" -v cmd=\"$NEW_CMD\" 'BEGIN{hit=0; pat=\"--[[:space:]]*Name:[[:space:]]*\\\"\" kn \"\\\"\"} $0 ~ pat {hit=1;print;next} hit==1 && /hl\\.bind\\(/{sub(/hl\\.dsp\\.exec_cmd\\(\"[^\"]*\"\\)/,\"hl.dsp.exec_cmd(\\\"\" cmd \"\\\")\");hit=0} {print}' \"$KB_LOCAL\" > \"$KB_LOCAL.tmp.$$\" && mv \"$KB_LOCAL.tmp.$$\" \"$KB_LOCAL\"; " +
            "  fi; " +
            "}; " +
            "B_DESK=\"$1\"; B_APP=\"$2\"; APPLY_FM=\"$3\"; FM_DESK=\"$4\"; FM_APP=\"$5\"; PORTAL=\"$6\"; CSV=\"$7\"; TERM_APP=\"$8\"; PKG=\"$9\"; TNAME=\"${10}\"; " +
            "APPLY_TERM=\"${11}\"; T_BIN=\"${12}\"; T_PREFIX=\"${13}\"; T_DESK=\"${14}\"; T_APP=\"${15}\"; T_RCSV=\"${16}\"; T_TFC=\"${17}\"; FM_CMD=\"${18}\"; " +
            "CFG=\"${XDG_CONFIG_HOME:-$HOME/.config}\"; " +
            "if [ -n \"$B_DESK\" ]; then " +
            "  xdg-settings set default-web-browser \"$B_DESK\" >/dev/null 2>&1 || true; " +
            "  for MT in x-scheme-handler/http x-scheme-handler/https text/html application/xhtml+xml; do " +
            "    set_mime_all \"$MT\" \"$B_DESK\"; " +
            "  done; " +
            "  qs -c CripertoShell ipc call shell pinDockApp \"$B_APP\" >/dev/null 2>&1 || true; " +
            "fi; " +
            "if [ \"$APPLY_TERM\" = \"1\" ]; then " +
            "  HYPR=\"$CFG/hypr\"; LOCAL=\"$HYPR/local\"; mkdir -p \"$LOCAL\"; " +
            "  ENV_BASE=\"$HYPR/defaults/env.lua\"; ENV_LOCAL=\"$LOCAL/env.local.lua\"; " +
            "  if [ -f \"$ENV_LOCAL\" ] || [ -f \"$ENV_BASE\" ]; then " +
            "    [ -f \"$ENV_LOCAL\" ] || printf '%s\\n' '-- Overrides locales de entorno (CripertoShell)' > \"$ENV_LOCAL\"; " +
            "    if grep -q '^[[:space:]]*hl\\.env(\"TERMINAL\"' \"$ENV_LOCAL\"; then " +
            "      awk -v tb=\"$T_BIN\" '{ if ($0 ~ /^[[:space:]]*hl\\.env\\(\"TERMINAL\",/) { sub(/\"[^\"]*\"\\)/, \"\\\"\" tb \"\\\")\") } print }' \"$ENV_LOCAL\" > \"$ENV_LOCAL.tmp.$$\" && mv \"$ENV_LOCAL.tmp.$$\" \"$ENV_LOCAL\"; " +
            "    else " +
            "      printf 'hl.env(\"TERMINAL\", \"%s\")\\n' \"$T_BIN\" >> \"$ENV_LOCAL\"; " +
            "    fi; " +
            "  fi; " +
            "  set_kb_shortcut \"config.shortcuts.terminal\" \"$T_BIN\"; " +
            "  for XTF in \"$CFG/xdg-terminals.list\" \"$CFG/hyprland-xdg-terminals.list\"; do " +
            "    if [ \"$XTF\" = \"$CFG/xdg-terminals.list\" ] || [ -f \"$XTF\" ]; then " +
            "      { printf '%s\\n' \"$T_DESK\"; [ -f \"$XTF\" ] && grep -Fxv \"$T_DESK\" \"$XTF\" || true; } > \"$XTF.tmp.$$\" && mv \"$XTF.tmp.$$\" \"$XTF\"; " +
            "    fi; " +
            "  done; " +
            "  TFC=\"$CFG/xdg-desktop-portal-termfilechooser/config\"; " +
            "  if [ -f \"$TFC\" ]; then " +
            "    if grep -q '^env=TERMCMD=' \"$TFC\"; then " +
            "      awk -v tc=\"$T_TFC\" '{ if ($0 ~ /^env=TERMCMD=/) { print \"env=TERMCMD=\" tc } else { print } }' \"$TFC\" > \"$TFC.tmp.$$\" && mv \"$TFC.tmp.$$\" \"$TFC\"; " +
            "    else " +
            "      printf 'env=TERMCMD=%s\\n' \"$T_TFC\" >> \"$TFC\"; " +
            "    fi; " +
            "  fi; " +
            "  qs -c CripertoShell ipc call shell replaceOrPinDockApp \"$T_RCSV\" \"$T_APP\" >/dev/null 2>&1 || true; " +
            "fi; " +
            "if [ \"$APPLY_FM\" = \"1\" ]; then " +
            "  if [ \"$TERM_APP\" = \"1\" ] && [ ! -f \"/usr/share/applications/$FM_DESK\" ]; then " +
            "    mkdir -p \"$HOME/.local/share/applications\"; " +
            "    printf '[Desktop Entry]\\nType=Application\\nName=%s\\nExec=%s %s %%u\\nIcon=system-file-manager\\nTerminal=false\\nMimeType=inode/directory;\\nCategories=System;FileManager;\\n' \"$TNAME\" \"$T_PREFIX\" \"$PKG\" > \"$HOME/.local/share/applications/$FM_DESK\"; " +
            "    update-desktop-database \"$HOME/.local/share/applications\" >/dev/null 2>&1 || true; " +
            "  fi; " +
            "  set_mime_all \"inode/directory\" \"$FM_DESK\"; " +
            "  if [ -n \"$FM_CMD\" ]; then " +
            "    set_kb_shortcut \"config.shortcuts.filemanager\" \"$FM_CMD\"; " +
            "    set_kb_shortcut \"config.shortcuts.explorer\" \"$FM_CMD\"; " +
            "  fi; " +
            "  PDIR=\"$CFG/xdg-desktop-portal\"; " +
            "  mkdir -p \"$PDIR\"; " +
            "  for PF in \"$PDIR/portals.conf\" \"$PDIR/hyprland-portals.conf\"; do " +
            "    if [ \"$PF\" = \"$PDIR/portals.conf\" ] || [ -f \"$PF\" ]; then " +
            "      if [ ! -f \"$PF\" ]; then printf '[preferred]\\ndefault=hyprland;gtk\\n' > \"$PF\"; fi; " +
            "      if grep -q '^org\\.freedesktop\\.impl\\.portal\\.FileChooser=' \"$PF\"; then " +
            "        sed -i \"s/^org\\.freedesktop\\.impl\\.portal\\.FileChooser=.*/org.freedesktop.impl.portal.FileChooser=$PORTAL/\" \"$PF\"; " +
            "      else " +
            "        printf 'org.freedesktop.impl.portal.FileChooser=%s\\n' \"$PORTAL\" >> \"$PF\"; " +
            "      fi; " +
            "    fi; " +
            "  done; " +
            "  systemctl --user try-restart xdg-desktop-portal xdg-desktop-portal-gtk xdg-desktop-portal-kde xdg-desktop-portal-termfilechooser >/dev/null 2>&1 || true; " +
            "  qs -c CripertoShell ipc call shell replaceOrPinDockApp \"$CSV\" \"$FM_APP\" >/dev/null 2>&1 || true; " +
            "fi; " +
            "if [ \"$APPLY_TERM\" = \"1\" ] || [ \"$APPLY_FM\" = \"1\" ]; then " +
            "  hyprctl reload >/dev/null 2>&1 || true; " +
            "fi"

        applyDefaultsProc.command = [
            "/bin/sh", "-c", script, "_",
            bDesk, bAppId, applyFm ? "1" : "0", fmDesk, fmAppId,
            portalBackend, replaceCsv, isTerm ? "1" : "0", termExec, termName,
            applyTerm ? "1" : "0", tBin, tExecPrefix, tDesk, tAppId, tReplaceCsv, tTfcCmd, fmCmd
        ]
        applyDefaultsProc.running = true
    }

    function _updateCatalogFromEntries(entries) {
        var metaMap = Object.assign({}, page._pkgMetaMap)
        var bSet = {}
        var fSet = {}
        var tSet = {}
        for (var i = 0; i < page.browserPackages.length; i++) bSet[page.browserPackages[i]] = true
        for (var j = 0; j < page.fileManagerPackages.length; j++) fSet[page.fileManagerPackages[j]] = true
        for (var t = 0; t < page.terminalPackages.length; t++) tSet[page.terminalPackages[t]] = true

        var bList = []
        var fList = []
        var tList = []
        for (var k = 0; k < entries.length; k++) {
            var e = entries[k]
            if (!e || !e.pkg) continue
            metaMap[e.pkg] = e
            if (bSet[e.pkg]) bList.push(e)
            else if (fSet[e.pkg]) fList.push(e)
            else if (tSet[e.pkg]) tList.push(e)
        }
        page._pkgMetaMap = metaMap
        if (bList.length > 0) page.browsersList = bList
        if (fList.length > 0) page.fileManagersList = fList
        if (tList.length > 0) page.terminalsList = tList
    }

    function _markListInstalled(list, pkgsSet) {
        var out = []
        for (var i = 0; i < list.length; i++) {
            var item = list[i]
            out.push(pkgsSet[item.pkg] ? Object.assign({}, item, { installed: true }) : item)
        }
        return out
    }

    function _replaceListEntry(list, pkgName, freshObj) {
        var copy = list.slice()
        for (var i = 0; i < copy.length; i++) {
            if (copy[i] && copy[i].pkg === pkgName) copy[i] = freshObj
        }
        return copy
    }

    function _markPkgsInstalledInModel(pkgsSet) {
        var metaMap = Object.assign({}, page._pkgMetaMap)
        for (var p in pkgsSet) {
            if (metaMap[p]) {
                metaMap[p] = Object.assign({}, metaMap[p], { installed: true })
            }
        }
        page._pkgMetaMap = metaMap
        page.browsersList = _markListInstalled(page.browsersList, pkgsSet)
        page.fileManagersList = _markListInstalled(page.fileManagersList, pkgsSet)
        page.terminalsList = _markListInstalled(page.terminalsList, pkgsSet)
    }

    function _runNextInstallBatch() {
        if (page._installBatches.length === 0) {
            if (page._pendingRefreshPkgs.length > 0) {
                postInstallProc.command = [ConfigIO.qsHelperBin, "pkg-catalog"].concat(page._pendingRefreshPkgs)
                postInstallProc.running = true
            } else {
                page.installingPkg = ""
                page._applyAllDefaultsAndFinish()
            }
            return
        }

        var batch = page._installBatches.shift()
        page.installingPkg = batch.ownerPkg
        installProc.stderrTail = ""
        var askpass = ConfigIO.shellDir + "/modules/polkit/asksudo"

        if (batch.repoType === "pacman") {
            installProc.command = [
                "env", "SUDO_ASKPASS=" + askpass,
                "sudo", "-A", "pacman", "-S", "--needed", "--noconfirm"
            ].concat(batch.pkgs)
        } else {
            installProc.command = [
                "/bin/sh", "-c",
                "H=$(command -v paru || command -v yay || true); " +
                "if [ -z \"$H\" ]; then echo 'No se encontró helper AUR (paru/yay)' >&2; exit 127; fi; " +
                "AP=\"$1\"; shift; " +
                "env SUDO_ASKPASS=\"$AP\" \"$H\" -S --needed --noconfirm --sudo sudo --sudoflags -A \"$@\"",
                "_", askpass
            ].concat(batch.pkgs)
        }
        installProc.running = true
    }

    function commitAndProceed() {
        if (page.isInstalling) return
        page.errorText = ""

        var missing = page._collectMissingPackages()
        if (missing.length === 0) {
            page._applyAllDefaultsAndFinish()
            return
        }

        var refreshPkgs = []
        var pacmanPkgs = []
        var aurPkgs = []
        var pacmanOwner = ""
        var aurOwner = ""
        for (var i = 0; i < missing.length; i++) {
            var m = missing[i]
            refreshPkgs.push(m.pkg)
            if (m.repoType === "pacman") {
                pacmanPkgs.push(m.pkg)
                if (pacmanOwner === "") pacmanOwner = m.ownerPkg
            } else {
                aurPkgs.push(m.pkg)
                if (aurOwner === "") aurOwner = m.ownerPkg
            }
        }

        if (page.testMode) {
            page.installingPkg = pacmanOwner || aurOwner
            page._pendingRefreshPkgs = refreshPkgs
            console.log("[Welcome TEST] Simulando instalación --noconfirm:", JSON.stringify({ pacman: pacmanPkgs, aur: aurPkgs }))
            testInstallTimer.restart()
            return
        }

        var batches = []
        if (pacmanPkgs.length > 0) batches.push({ repoType: "pacman", pkgs: pacmanPkgs, ownerPkg: pacmanOwner })
        if (aurPkgs.length > 0) batches.push({ repoType: "aur", pkgs: aurPkgs, ownerPkg: aurOwner })

        page._pendingRefreshPkgs = refreshPkgs
        page._installBatches = batches
        page._runNextInstallBatch()
    }

    Timer {
        id: testInstallTimer
        interval: 900
        repeat: false
        onTriggered: {
            var pkgSet = {}
            for (var i = 0; i < page._pendingRefreshPkgs.length; i++) {
                pkgSet[page._pendingRefreshPkgs[i]] = true
            }
            page._markPkgsInstalledInModel(pkgSet)
            page._pendingRefreshPkgs = []
            page.installingPkg = ""
            page._applyAllDefaultsAndFinish()
        }
    }

    Process {
        id: defaultAppsProc
        running: true
        command: [
            "/bin/sh", "-c",
            "CFG=\"${XDG_CONFIG_HOME:-$HOME/.config}\"; " +
            "B=$(xdg-settings get default-web-browser 2>/dev/null || true); " +
            "F=$(xdg-mime query default inode/directory 2>/dev/null || true); " +
            "DATA=\"${XDG_DATA_HOME:-$HOME/.local/share}\"; " +
            "case \"$F\" in \"\"|kitty-open.desktop|nautilus-autorun-software.desktop|org.gnome.baobab.desktop) F=\"\" ;; *) [ -f \"$DATA/applications/$F\" ] || [ -f \"/usr/local/share/applications/$F\" ] || [ -f \"/usr/share/applications/$F\" ] || F=\"\" ;; esac; " +
            "T=''; " +
            "for KB in \"$CFG/hypr/local/keybinduser.local.lua\" \"$CFG/hypr/defaults/keybinduser.lua\" \"$CFG/hypr/keybinduser.lua\"; do " +
            "  if [ -f \"$KB\" ]; then " +
            "    T=$(awk 'BEGIN{h=0} /--[[:space:]]*Name:[[:space:]]*\"config\\.shortcuts\\.terminal\"/{h=1;next} h==1 && /hl\\.bind\\(/{if (match($0, /hl\\.dsp\\.exec_cmd\\(\"[^\"]*\"\\)/)) { s=substr($0, RSTART+17, RLENGTH-19); print s; exit } h=0}' \"$KB\"); " +
            "    [ -n \"$T\" ] && break; " +
            "  fi; " +
            "done; " +
            "if [ -z \"$T\" ]; then " +
            "  for EF in \"$CFG/hypr/local/env.local.lua\" \"$CFG/hypr/defaults/env.lua\" \"$CFG/hypr/env.lua\"; do " +
            "    if [ -f \"$EF\" ]; then " +
            "      T=$(sed -nE 's/.*hl\\.env\\(\"TERMINAL\",[[:space:]]*\"([^\"]+)\"\\).*/\\1/p' \"$EF\" | head -n1); " +
            "      [ -n \"$T\" ] && break; " +
            "    fi; " +
            "  done; " +
            "fi; " +
            "[ -z \"$T\" ] && T=\"$TERMINAL\"; " +
            "printf 'B=%s\\nF=%s\\nT=%s\\n' \"$B\" \"$F\" \"$T\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = (text || "").split("\n")
                for (var i = 0; i < lines.length; i++) {
                    if (lines[i].indexOf("B=") === 0) page.defaultBrowserDesktop = lines[i].substring(2).trim()
                    else if (lines[i].indexOf("F=") === 0) page.defaultFileManagerDesktop = lines[i].substring(2).trim()
                    else if (lines[i].indexOf("T=") === 0) page.defaultTerminalPkg = page._normalizeTerminalPkg(lines[i].substring(2))
                }
                if (page._catalogLoaded) page._applyInitialSelections()
            }
        }
    }

    Process {
        id: catalogProc
        running: true
        command: [ConfigIO.qsHelperBin, "pkg-catalog"]
            .concat(page.browserPackages)
            .concat(page.fileManagerPackages)
            .concat(page.terminalPackages)
            .concat(page.companionPackages)
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var parsed = JSON.parse((text || "[]").trim())
                    if (Array.isArray(parsed)) {
                        var initMap = {}
                        for (var i = 0; i < parsed.length; i++) {
                            if (parsed[i] && parsed[i].installed) initMap[parsed[i].pkg] = true
                        }
                        page._initialInstalledMap = initMap
                        page._updateCatalogFromEntries(parsed)
                        page._catalogLoaded = true
                        page._applyInitialSelections()
                    }
                } catch (e) {
                    console.warn("[WelcomeAppsPage] Error parsing pkg-catalog:", e)
                }
            }
        }
    }

    Process {
        id: installProc
        property string stderrTail: ""
        running: false
        stderr: SplitParser {
            onRead: line => {
                if (line && line.trim() !== "") {
                    installProc.stderrTail = line.trim()
                }
            }
        }
        onExited: (code, status) => {
            var failedPkg = page.installingPkg
            if (code === 0) {
                page._runNextInstallBatch()
            } else {
                page._installBatches = []
                page._pendingRefreshPkgs = []
                page.installingPkg = ""
                var msg = I18n.t("welcome.apps.install_error", "No se pudo instalar %1").replace("%1", failedPkg)
                if (installProc.stderrTail !== "") msg += " — " + installProc.stderrTail
                page.errorText = msg
            }
        }
    }

    Process {
        id: postInstallProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var arr = JSON.parse((text || "[]").trim())
                    if (Array.isArray(arr) && arr.length > 0) {
                        var metaMap = Object.assign({}, page._pkgMetaMap)
                        var pkgSet = {}
                        for (var i = 0; i < arr.length; i++) {
                            if (arr[i] && arr[i].pkg) {
                                metaMap[arr[i].pkg] = arr[i]
                                if (arr[i].installed) pkgSet[arr[i].pkg] = true
                            }
                        }
                        page._pkgMetaMap = metaMap
                        page._markPkgsInstalledInModel(pkgSet)

                        var b = page.selectedBrowserItem
                        var fm = page.selectedFileManagerItem
                        var term = page.selectedTerminalItem
                        for (var j = 0; j < arr.length; j++) {
                            var fresh = arr[j]
                            if (!fresh) continue
                            if (b && fresh.pkg === b.pkg) page.browsersList = page._replaceListEntry(page.browsersList, b.pkg, fresh)
                            if (fm && fresh.pkg === fm.pkg) page.fileManagersList = page._replaceListEntry(page.fileManagersList, fm.pkg, fresh)
                            if (term && fresh.pkg === term.pkg) page.terminalsList = page._replaceListEntry(page.terminalsList, term.pkg, fresh)
                        }
                    }
                } catch (e) {}
                page._pendingRefreshPkgs = []
                page.installingPkg = ""
                page._applyAllDefaultsAndFinish()
            }
        }
        onExited: (code, status) => {
            if (code !== 0 && page.installingPkg !== "") {
                page._pendingRefreshPkgs = []
                page.installingPkg = ""
                page._applyAllDefaultsAndFinish()
            }
        }
    }

    Process {
        id: applyDefaultsProc
        running: false
        onExited: (code, status) => {
            page.applyingDefaults = false
            page.completed()
        }
    }

    Component.onDestruction: {
        testInstallTimer.stop()
        if (defaultAppsProc.running) defaultAppsProc.running = false
        if (catalogProc.running) catalogProc.running = false
        if (installProc.running) installProc.running = false
        if (postInstallProc.running) postInstallProc.running = false
        if (applyDefaultsProc.running) applyDefaultsProc.running = false
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 36
        anchors.leftMargin: 44
        anchors.rightMargin: 44
        anchors.bottomMargin: 88
        spacing: 16

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: I18n.t("welcome.apps.title", "Configurar Aplicaciones")
                    color: Theme.text
                    font {
                        family: Theme.fontFamilyDisplay
                        pixelSize: Math.round(24 * Theme.fontSizeScale)
                        bold: true
                    }
                }

                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: I18n.t("welcome.apps.subtitle", "Elegí tus aplicaciones principales")
                    color: Theme.muted
                    font {
                        family: Theme.fontFamily
                        pixelSize: Theme.fontSizeBody
                    }
                }
            }

            Rectangle {
                visible: page.testMode
                Layout.alignment: Qt.AlignTop
                implicitWidth: testPillLbl.implicitWidth + 18
                implicitHeight: 24
                radius: 12
                color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.18)
                border.width: 1
                border.color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.45)

                Text {
                    id: testPillLbl
                    anchors.centerIn: parent
                    text: I18n.t("welcome.apps.test_mode", "Modo test (sin instalar)")
                    color: Theme.warning
                    font {
                        family: Theme.fontFamily
                        pixelSize: Theme.fontSizeSmall
                        bold: true
                    }
                }
            }
        }

        Rectangle {
            visible: page.errorText !== ""
            Layout.fillWidth: true
            implicitHeight: errLbl.implicitHeight + 16
            radius: 8
            color: Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.16)
            border.width: 1
            border.color: Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.45)

            Text {
                id: errLbl
                anchors.fill: parent
                anchors.margins: 8
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                text: page.errorText
                color: Theme.text
                wrapMode: Text.WordWrap
                font {
                    family: Theme.fontFamily
                    pixelSize: Theme.fontSizeBodySecondary
                }
            }
        }

        Flickable {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentHeight: contentCol.implicitHeight + 12
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: CustomScrollBar { id: vbar }

            ColumnLayout {
                id: contentCol
                width: scroll.width - vbar.reservedSpace
                spacing: 12

                SettingsHeader {
                    title: I18n.t("welcome.apps.cat_browsers", "Navegadores")
                    topSpacing: 4
                    bottomSpacing: 2
                }

                GridLayout {
                    id: browsersGrid
                    Layout.fillWidth: true
                    columns: Math.max(1, Math.min(4, Math.floor((contentCol.width + 12) / 260)))
                    columnSpacing: 12
                    rowSpacing: 12

                    Repeater {
                        model: page.browsersList
                        delegate: WelcomeAppCard {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredWidth: Math.floor((browsersGrid.width - (browsersGrid.columns - 1) * browsersGrid.columnSpacing) / browsersGrid.columns)

                            pkg: modelData.pkg || ""
                            name: page._displayNameFor(modelData, false)
                            description: modelData.description || ""
                            iconUrl: modelData.iconUrl || ""
                            fallbackIconName: "travel-explore.svg"
                            installed: !!modelData.installed
                            isDefault: !!modelData.installed && page.defaultBrowserDesktop !== "" && modelData.desktopId === page.defaultBrowserDesktop
                            selected: page.selectedBrowserPkg === modelData.pkg
                            installing: page.installingPkg === modelData.pkg
                            interactionBlocked: page.isInstalling
                            onClicked: {
                                page.errorText = ""
                                page.selectedBrowserPkg = modelData.pkg
                            }
                        }
                    }
                }

                SettingsHeader {
                    title: I18n.t("welcome.apps.cat_file_managers", "Exploradores de archivos")
                    topSpacing: 18
                    bottomSpacing: 2
                }

                GridLayout {
                    id: fileManagersGrid
                    Layout.fillWidth: true
                    columns: Math.max(1, Math.min(4, Math.floor((contentCol.width + 12) / 260)))
                    columnSpacing: 12
                    rowSpacing: 12

                    Repeater {
                        model: page.fileManagersList
                        delegate: WelcomeAppCard {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredWidth: Math.floor((fileManagersGrid.width - (fileManagersGrid.columns - 1) * fileManagersGrid.columnSpacing) / fileManagersGrid.columns)

                            pkg: modelData.pkg || ""
                            name: page._displayNameFor(modelData, true)
                            description: modelData.description || ""
                            iconUrl: modelData.iconUrl || ""
                            fallbackIconName: "folder.svg"
                            installed: !!modelData.installed
                            isDefault: !!modelData.installed && page.defaultFileManagerDesktop !== "" && modelData.desktopId === page.defaultFileManagerDesktop
                            selected: page.selectedFileManagerPkg === modelData.pkg
                            installing: page.installingPkg === modelData.pkg
                            interactionBlocked: page.isInstalling
                            onClicked: {
                                page.errorText = ""
                                page.selectedFileManagerPkg = modelData.pkg
                                page.fileManagerUserSelected = true
                            }
                        }
                    }
                }

                SettingsHeader {
                    title: I18n.t("welcome.apps.cat_terminals", "Terminales")
                    topSpacing: 18
                    bottomSpacing: 2
                }

                GridLayout {
                    id: terminalsGrid
                    Layout.fillWidth: true
                    columns: Math.max(1, Math.min(4, Math.floor((contentCol.width + 12) / 260)))
                    columnSpacing: 12
                    rowSpacing: 12

                    Repeater {
                        model: page.terminalsList
                        delegate: WelcomeAppCard {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredWidth: Math.floor((terminalsGrid.width - (terminalsGrid.columns - 1) * terminalsGrid.columnSpacing) / terminalsGrid.columns)

                            pkg: modelData.pkg || ""
                            name: page._displayNameFor(modelData, false)
                            description: modelData.description || ""
                            iconUrl: modelData.iconUrl || ""
                            fallbackIconName: "terminal.svg"
                            installed: !!modelData.installed
                            isDefault: !!modelData.installed && page.defaultTerminalPkg !== "" && modelData.pkg === page.defaultTerminalPkg
                            selected: page.selectedTerminalPkg === modelData.pkg
                            installing: page.installingPkg === modelData.pkg
                            interactionBlocked: page.isInstalling
                            onClicked: {
                                page.errorText = ""
                                page.selectedTerminalPkg = modelData.pkg
                                page.terminalUserSelected = true
                            }
                        }
                    }
                }
            }
        }
    }
}
