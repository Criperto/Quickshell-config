// AppLauncher.qml ─── Lanzador de aplicaciones (componente embebido)
// Refactor:
//   Antes: ShellRoot independiente, lanzado con `qs -p`. Cada apertura iniciaba
//   un proceso qs nuevo + cargaba caché → ~300-500ms de delay.
//   Ahora: Scope embebido en shell.qml. Caché y procesos auxiliares se cargan
//   1× al arranque del shell. Apertura es instantánea (toggle de visible).
// Trigger: qs ipc call panel launcher (definido en shell.qml)
// Controles:
// Escribir Buscar apps
// ↑ / ↓ o Scroll Navegar resultados
// Enter / send Lanzar app seleccionada
// Clic en ítem Lanzar esa app
// Escape / clic fuera Cerrar (oculta, no destruye)

import CripertoShell 1.0
import "LauncherMatchUtils.js" as MatchUtils
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland

Scope {
    id: root

    property var sharedShell: null
    readonly property string ownerId: "app"
    readonly property var shell: root.sharedShell ? root.sharedShell : localShellLoader.item
    readonly property bool _ownsShell: Boolean(root.shell && root.shell.activeOwnerId === root.ownerId)
    property bool _sessionOpen: false
    property int  _lockEpoch: 0
    property real _bodyOpacity: 1.0
    property bool _fadingOut: false

    Behavior on _bodyOpacity {
        id: bodyFadeAnim
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 150 }
    }

    Loader {
        id: localShellLoader
        active: !root.sharedShell
        sourceComponent: LauncherCardShell {
            layerNamespace: AppService.effectiveBgOpacity < 0.50 ? "qsf-app-launcher" : "qs-app-launcher"
        }
    }

    // Soporte Multi-Monitor Dinámico y ciclo de vida delegado en LauncherCardShell
    readonly property bool active: Boolean(root.shell && root.shell.active && root._ownsShell)
    readonly property bool _windowVisible: Boolean(root.shell && root.shell.windowVisible && (root._ownsShell || root._fadingOut))
    readonly property ShellScreen targetScreen: root.shell ? root.shell.targetScreen : null
    readonly property real monitorOpacity: root.shell ? root.shell.monitorOpacity : 1.0

    function resolveFocusedScreen(): ShellScreen {
        return shell ? shell.resolveFocusedScreen() : null;
    }

    function isDifferentMonitor(focused: ShellScreen): bool {
        return shell ? shell.isDifferentMonitor(focused) : false;
    }

    function migrateToMonitor(screen: ShellScreen) {
        if (shell) shell.migrateToMonitor(screen);
    }

    function forceHideImmediate() {
        if (shell && root._ownsShell) shell.forceHideImmediate();
    }

    // Ícono de ítem de lista: usa la cadena COMPLETA de candidatos de
    // AppService.iconCandidates() (appId directo → window-class →
    // variantes de nombre → tema activo vía IconResolver → hicolor),
    // la misma que usa AppIcon.qml. AppService.resolveIcon() (legado)
    // sólo probaba el nombre literal del campo Icon= del .desktop, sin
    // variantes ni fallback real — por eso caía directo al ícono default
    // apenas ese nombre no calzaba exacto con un archivo indexado.
    function resolveAppIcon(entry) {
        if (!entry) return ""
        var cands = AppService.iconCandidates(entry.id || entry.icon || "")
        return cands.length > 0 ? cands[0] : ""
    }

    // Normaliza el texto quitando acentos y signos de puntuación comunes
    function cleanText(str) {
        if (shell) return shell.cleanText(str, true);
        if (!str) return "";
        return String(str).normalize("NFD")
                  .replace(/[\u0300-\u036f]/g, "")
                  .toLowerCase()
                  .replace(/[.,\/#!$%\^&\*;:{}=\-_`~()]/g, "");
    }

    // ── Lockfiles para exclusión mutua con fallback standalone ────────────────
    readonly property string _xdgDir: Quickshell.env("XDG_RUNTIME_DIR") || ("/tmp/qs-runtime-" + (Quickshell.env("USER") || "user"))
    readonly property string _clipPreviewDir: _xdgDir + "/qs-cliphist-preview"
    readonly property string lockFile: _xdgDir + "/qs-app-launcher.lock"
    readonly property string otherLockFile: _xdgDir + "/qs-custom-launcher.lock"

    function _extractClipId(rawValue) {
        if (!rawValue) return "";
        var s = String(rawValue);
        var tabIdx = s.indexOf("\t");
        if (tabIdx > 0) return s.substring(0, tabIdx);
        var spaceIdx = s.search(/\s/);
        return spaceIdx > 0 ? s.substring(0, spaceIdx) : s;
    }

    readonly property bool effectiveHighContrast: Boolean(shell && shell.effectiveHighContrast)

    function selectionFgColor(baseColor) {
        return shell ? shell.selectionFgColor(baseColor) : baseColor;
    }

    // ── Máquina de estados de modo ────────────────────────────────────────────
    // "apps" | "clipboard" | "emoji" | "windows" | "files"
    property string activeMode: "apps"
    readonly property bool clipMode: activeMode === "clipboard"
    readonly property bool emojiMode: activeMode === "emoji"

    function detectModeForText(text) {
        if (!text || text === "") return "apps";
        if (text.startsWith(";")) return "emoji";
        if (text.startsWith(":")) return "clipboard";
        if (AppService.enable_window_switcher) {
            var pref = AppService.window_switcher_prefix || "both";
            if ((pref === "both" || pref === "@") && text.startsWith("@")) return "windows";
            if ((pref === "both" || pref === "w:") && text.startsWith("w:")) return "windows";
        }
        if (AppService.enable_file_search && (text.startsWith("/") || text.startsWith("~"))) {
            return "files";
        }
        return "apps";
    }

    function _windowQueryFromText(text) {
        if (!text) return "";
        if (text.startsWith("@")) return text.slice(1);
        if (text.startsWith("w:")) return text.slice(2);
        return text;
    }

    function _stripActiveModePrefix(text) {
        if (!text) return "";
        if (activeMode === "emoji" && text.startsWith(";")) return text.slice(1);
        if (activeMode === "clipboard" && text.startsWith(":")) return text.slice(1);
        if (activeMode === "windows") return _windowQueryFromText(text);
        if (activeMode === "files") return "";
        return text;
    }

    function _normalizeAddr(addr) {
        if (!addr) return "";
        var s = String(addr).trim();
        if (s === "") return "";
        return s.startsWith("0x") ? s : ("0x" + s);
    }

    // ── Estado Apps ───────────────────────────────────────────────────────────
    property var baseFiltered: []
    property var filteredApps: []
    property int selectedIndex: 0
    property int selectedActionIndex: 0
    property string calcResult: ""
    property string calcQuery: ""
    property var calcHistory: []
    property string _activeAppQuery: ""
    property var _runningAppWindows: ({})
    property int _runningWindowsVersion: 0
    property int _actionsVersion: 0
    readonly property int _deCount: AppService.apps.length

    function recordCalcHistory(expr, result) {
        var e = String(expr || "").trim();
        var r = String(result || "").trim();
        if (!e || !r) return;
        var list = (root.calcHistory || []).filter(function(it) {
            return !(it && it.expr === e && it.result === r);
        });
        list.unshift({ expr: e, result: r });
        if (list.length > 10) list = list.slice(0, 10);
        root.calcHistory = list;
    }

    function _buildCalcHistoryRows() {
        var hist = root.calcHistory || [];
        var rows = [];
        for (var i = 0; i < hist.length; i++) {
            var h = hist[i];
            if (!h || !h.result) continue;
            rows.push({
                name: h.expr + " = " + h.result,
                calcValue: h.result,
                calcExpr: h.expr,
                isCalc: true,
                isCalcHistory: true,
                command: [],
                icon: "",
                runInTerminal: false
            });
        }
        return rows;
    }

    function _collectHyprlandWindows() {
        var tls = (typeof Hyprland !== "undefined" && Hyprland.toplevels && Hyprland.toplevels.values)
            ? Hyprland.toplevels.values : [];
        var hasOverview = typeof OverviewState !== "undefined";
        var clientsMap = (hasOverview && OverviewState.clientsByAddr)
            ? OverviewState.clientsByAddr : ({});
        var clientsLoaded = hasOverview && Boolean(OverviewState.clientsLoaded);
        var mons = (typeof Hyprland !== "undefined" && Hyprland.monitors && Hyprland.monitors.values)
            ? Hyprland.monitors.values : [];
        var monById = ({});
        for (var mi = 0; mi < mons.length; mi++) {
            if (mons[mi] && mons[mi].id !== undefined && mons[mi].name) {
                monById[mons[mi].id] = mons[mi].name;
            }
        }

        var tlByAddr = ({});
        for (var ti = 0; ti < tls.length; ti++) {
            var tObj = tls[ti];
            if (!tObj) continue;
            var tAddr = root._normalizeAddr(tObj.address);
            if (tAddr) tlByAddr[tAddr] = tObj;
        }

        var seenAddrs = ({});
        var raw = [];

        function pushRaw(addr, cls, title, wsId, wsName, monName, fh) {
            if (!addr || seenAddrs[addr]) return;
            if (wsId <= 0 && wsName === "") return;
            seenAddrs[addr] = true;
            raw.push({
                address: addr,
                cls: cls,
                title: title,
                wsId: wsId,
                wsName: wsName,
                monName: monName,
                fh: fh
            });
        }

        if (clientsLoaded) {
            var useLiveFilter = tls.length > 0 && (typeof OverviewState === "undefined" || !OverviewState.visible);
            for (var cAddr in clientsMap) {
                var c = clientsMap[cAddr];
                if (!c || c.mapped === false) continue;
                var normC = root._normalizeAddr(c.address || cAddr);
                if (!normC) continue;
                var liveTl = tlByAddr[normC] || null;
                if (useLiveFilter && !liveTl) continue;
                var cCls = (c["class"] !== undefined && String(c["class"]) !== "")
                    ? String(c["class"])
                    : (c.initialClass ? String(c.initialClass) : "");
                var cTitle = (c.title && String(c.title).trim() !== "")
                    ? String(c.title)
                    : ((liveTl && liveTl.title) ? String(liveTl.title) : "");
                var cWsId = (c.workspace && c.workspace.id !== undefined) ? c.workspace.id : -1;
                var cWsName = (c.workspace && c.workspace.name) ? String(c.workspace.name) : "";
                var cMon = (liveTl && liveTl.monitor && liveTl.monitor.name)
                    ? String(liveTl.monitor.name)
                    : ((c.monitor !== undefined && monById[c.monitor]) ? monById[c.monitor] : "");
                var cFh = (typeof c.focusHistoryID === "number") ? c.focusHistoryID : Number.MAX_SAFE_INTEGER;
                pushRaw(normC, cCls, cTitle, cWsId, cWsName, cMon, cFh);
            }
            for (var li = 0; li < tls.length; li++) {
                var ltl = tls[li];
                if (!ltl) continue;
                var lAddr = root._normalizeAddr(ltl.address);
                if (!lAddr || seenAddrs[lAddr]) continue;
                var lIpc = ltl.lastIpcObject || null;
                if (!lIpc || lIpc.mapped === false) continue;
                var lCls = (lIpc["class"] !== undefined) ? String(lIpc["class"]) : (ltl.appId ? String(ltl.appId) : "");
                var lTitle = ltl.title ? String(ltl.title) : (lIpc.title ? String(lIpc.title) : "");
                var lWsId = (lIpc.workspace && lIpc.workspace.id !== undefined) ? lIpc.workspace.id : ((ltl.workspace && ltl.workspace.id !== undefined) ? ltl.workspace.id : -1);
                var lWsName = (lIpc.workspace && lIpc.workspace.name) ? String(lIpc.workspace.name) : ((ltl.workspace && ltl.workspace.name) ? String(ltl.workspace.name) : "");
                var lMon = (ltl.monitor && ltl.monitor.name) ? String(ltl.monitor.name) : ((lIpc.monitor !== undefined && monById[lIpc.monitor]) ? monById[lIpc.monitor] : "");
                var lFh = (typeof lIpc.focusHistoryID === "number") ? lIpc.focusHistoryID : Number.MAX_SAFE_INTEGER;
                pushRaw(lAddr, lCls, lTitle, lWsId, lWsName, lMon, lFh);
            }
            return raw;
        }

        for (var i = 0; i < tls.length; i++) {
            var tl = tls[i];
            if (!tl) continue;
            var addr = root._normalizeAddr(tl.address);
            if (!addr) continue;
            var client = clientsMap[addr] || null;
            var ipc = tl.lastIpcObject || null;
            if (!client && (!ipc || ipc.mapped === false)) continue;
            if (client && client.mapped === false) continue;
            var cls = (client && client["class"] !== undefined)
                ? String(client["class"])
                : ((ipc && ipc["class"] !== undefined)
                    ? String(ipc["class"])
                    : ((client && client.initialClass) ? String(client.initialClass) : ""));
            var title = (tl.title && String(tl.title).trim() !== "")
                ? String(tl.title)
                : ((client && client.title) ? String(client.title) : "");
            var wsId = (client && client.workspace && client.workspace.id !== undefined)
                ? client.workspace.id
                : ((tl.workspace && tl.workspace.id !== undefined) ? tl.workspace.id : -1);
            var wsName = (client && client.workspace && client.workspace.name)
                ? String(client.workspace.name)
                : ((tl.workspace && tl.workspace.name) ? String(tl.workspace.name) : "");
            var monName = (tl.monitor && tl.monitor.name)
                ? String(tl.monitor.name)
                : ((tl.workspace && tl.workspace.monitor && tl.workspace.monitor.name)
                    ? String(tl.workspace.monitor.name)
                    : ((client && client.monitor !== undefined && monById[client.monitor]) ? monById[client.monitor] : ""));
            var fh = (client && typeof client.focusHistoryID === "number")
                ? client.focusHistoryID : Number.MAX_SAFE_INTEGER;
            pushRaw(addr, cls, title, wsId, wsName, monName, fh);
        }

        return raw;
    }

    function _rebuildRunningAppWindows() {
        if (!AppService.focus_or_launch) {
            if (Object.keys(root._runningAppWindows || {}).length > 0) {
                root._runningAppWindows = ({});
                root._runningWindowsVersion++;
            }
            return;
        }
        var rawWins = root._collectHyprlandWindows();
        var map = ({});

        for (var i = 0; i < rawWins.length; i++) {
            var w = rawWins[i];
            var app = AppService.appByWindowClass(w.cls, w.title);
            if (!app || !app.id) continue;
            var appId = String(app.id);
            var appIdLower = appId.toLowerCase();
            var existing = map[appIdLower];
            if (!existing) {
                var info = {
                    address: w.address,
                    workspaceId: w.wsId,
                    count: 1,
                    focusHistoryID: w.fh
                };
                map[appId] = info;
                map[appIdLower] = info;
            } else {
                existing.count += 1;
                if (w.fh < existing.focusHistoryID) {
                    existing.address = w.address;
                    existing.workspaceId = w.wsId;
                    existing.focusHistoryID = w.fh;
                }
            }
        }

        root._runningAppWindows = map;
        root._runningWindowsVersion++;
    }

    function getRunningWindowForApp(app) {
        if (!app || !app.id || !root._runningAppWindows) return null;
        return root._runningAppWindows[app.id] || root._runningAppWindows[String(app.id).toLowerCase()] || null;
    }

    function _resolveRawCommand(app) {
        if (!app) return "";
        if (app.execString && String(app.execString).trim() !== "") return String(app.execString).trim();
        if (app.exec && String(app.exec).trim() !== "") return String(app.exec).trim();
        if (app.command && app.command.length !== undefined) {
            try {
                var joined = Array.from(app.command).join(" ").trim();
                if (joined !== "") return joined;
            } catch (e) {}
        }
        return "";
    }

    function getRowActions(app) {
        var _av = root._actionsVersion;
        var _rv = root._runningWindowsVersion;
        if (!app || app.isBang || app.isEmoji || app.isWindow || app.isFile || app.isCalc) return [];
        var out = [];
        var desktopActions = app.id ? AppService.getActions(app.id) : [];
        var nativeActions = (!app.isVirtual && app.actions) ? app.actions : [];
        for (var i = 0; i < desktopActions.length; i++) {
            var dAct = desktopActions[i];
            if (!dAct) continue;
            var hasExec = dAct.exec && String(dAct.exec).trim() !== "";
            var hasNative = false;
            if (!app.isVirtual && !hasExec && nativeActions.length > 0 && dAct.id) {
                for (var ni = 0; ni < nativeActions.length; ni++) {
                    if (nativeActions[ni] && nativeActions[ni].id === dAct.id) {
                        hasNative = true;
                        break;
                    }
                }
            }
            if (!app.isVirtual && !hasExec && !hasNative) continue;
            out.push({
                kind: "desktop",
                desktopIndex: i,
                name: dAct.name || "",
                icon: "play.svg",
                app: app
            });
        }
        if (AppService.enable_app_quick_actions) {
            if (AppService.focus_or_launch && root.getRunningWindowForApp(app)) {
                out.push({
                    kind: "new_instance",
                    name: I18n.t("launcher.actions.new_instance", "Nueva instancia"),
                    icon: "add.svg",
                    app: app
                });
            }
            if (app.id && !app.isVirtual) {
                var cleanId = String(app.id).trim().replace(/\.desktop$/i, "");
                var isPinned = DockConfig.isPinned(cleanId);
                out.push({
                    kind: "dock_pin",
                    pinned: isPinned,
                    cleanId: cleanId,
                    name: isPinned
                        ? I18n.t("launcher.actions.unpin_dock", "Desfijar del dock")
                        : I18n.t("launcher.actions.pin_dock", "Fijar al dock"),
                    icon: "push-pin.svg",
                    app: app
                });
            }
            if (AppService.hasDiscreteGpu && !app.isVirtual) {
                out.push({
                    kind: "dgpu",
                    name: I18n.t("launcher.actions.launch_dgpu", "Ejecutar con GPU dedicada"),
                    icon: "rocket-launch.svg",
                    app: app
                });
            }
            if (root._resolveRawCommand(app) !== "") {
                out.push({
                    kind: "copy_cmd",
                    name: I18n.t("launcher.actions.copy_command", "Copiar comando"),
                    icon: "content-copy.svg",
                    app: app
                });
            }
        }
        return out;
    }

    function executeRowAction(actionObj) {
        if (!actionObj) return;
        if (actionObj.kind === "desktop") {
            if (actionObj.app && actionObj.app.id) {
                AppService.launchAction(actionObj.app.id, actionObj.desktopIndex);
            }
            root.hide();
            return;
        }
        if (actionObj.kind === "new_instance") {
            if (actionObj.app) AppService.launch(actionObj.app);
            root.hide();
            return;
        }
        if (actionObj.kind === "dock_pin") {
            var cid = actionObj.cleanId || "";
            if (cid !== "") {
                if (DockConfig.isPinned(cid)) {
                    DockConfig.unpin(cid);
                } else {
                    DockConfig.pin(cid);
                }
                root._actionsVersion++;
            }
            return;
        }
        if (actionObj.kind === "dgpu") {
            if (actionObj.app) AppService.launchOnDiscreteGpu(actionObj.app);
            root.hide();
            return;
        }
        if (actionObj.kind === "copy_cmd") {
            var app = actionObj.app;
            if (!app) return;
            var rawCmd = root._resolveRawCommand(app);
            var cleanCmd = rawCmd.replace(/%[fFuUiIckK]/g, "").trim();
            if (cleanCmd === "") cleanCmd = rawCmd;
            if (cleanCmd === "") return;
            if (typeof DependencyService !== "undefined" && !DependencyService.require("wl-copy", "Clipboard")) {
                root.hide();
                return;
            }
            Quickshell.execDetached(["wl-copy", "--", cleanCmd]);
            root.hide();
            return;
        }
    }

    // ── Estado Bang ───────────────────────────────────────────────────────────
    property bool bangMode: false
    property var  currentBangMatch: null

    // ── Estado Window Switcher ────────────────────────────────────────────────
    property var    winAllItems: []
    property var    winFilteredItems: []
    property int    winSelectedIndex: 0
    property string _activeWindowQuery: ""

    function resolveWindowIcon(item) {
        if (!item) return "";
        var cands = AppService.iconCandidates(item.appObj || item.appClass || item.appName || "");
        return cands.length > 0 ? cands[0] : "";
    }

    function winRebuildItems() {
        var rawWins = root._collectHyprlandWindows();
        var activeWsId = (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id !== undefined)
            ? Hyprland.focusedWorkspace.id
            : HyprlandEvents.getActiveWorkspaceId(resolveFocusedScreen(), -1);
        var activeAddr = root._normalizeAddr(HyprlandEvents.activeWindowAddress);

        var items = [];
        for (var i = 0; i < rawWins.length; i++) {
            var w = rawWins[i];
            if (!AppService.window_switcher_all_workspaces && activeWsId > 0 && w.wsId !== activeWsId) {
                continue;
            }
            var appObj = AppService.appByWindowClass(w.cls, w.title);
            var appName = (appObj && appObj.name) ? String(appObj.name) : w.cls;
            var wsLabel = "";
            if (w.wsId > 0) {
                wsLabel = String(w.wsId);
            } else if (w.wsName !== "") {
                wsLabel = w.wsName.replace(/^special:/, "");
                if (wsLabel === "") wsLabel = w.wsName;
            } else {
                wsLabel = "?";
            }
            var isActive = (activeAddr !== "" && activeAddr === w.address) || w.fh === 0;
            items.push({
                isWindow: true,
                address: w.address,
                title: w.title !== "" ? w.title : (appName !== "" ? appName : w.address),
                appName: appName,
                appClass: w.cls,
                appObj: appObj,
                wsId: w.wsId,
                wsLabel: wsLabel,
                monitorName: w.monName,
                focusHistoryID: w.fh,
                isActive: isActive,
                cleanHay: root.cleanText((w.title || "") + " " + (appName || "") + " " + (w.cls || "") + " " + wsLabel)
            });
        }

        items.sort(function(a, b) {
            if (a.focusHistoryID !== b.focusHistoryID) return a.focusHistoryID - b.focusHistoryID;
            if (a.wsId !== b.wsId) return a.wsId - b.wsId;
            return (a.title || "").localeCompare(b.title || "");
        });

        root.winAllItems = items;
    }

    function winFilterItems(query, preserveIndex) {
        if (resultsList) resultsList.mouseNavActive = false;
        var prevIdx = root.winSelectedIndex;
        var qRaw = (query || "").trim();
        root._activeWindowQuery = qRaw;
        if (qRaw === "") {
            root.winFilteredItems = root.winAllItems.slice();
            root.winSelectedIndex = preserveIndex
                ? Math.max(0, Math.min(prevIdx, root.winFilteredItems.length - 1))
                : 0;
            root.winFilteredItemsChanged();
            return;
        }
        var qClean = root.cleanText(qRaw);
        var tokens = qClean.split(/\s+/).filter(function(t) { return t.length > 0; });
        if (tokens.length === 0) {
            root.winFilteredItems = [];
            root.winSelectedIndex = 0;
            root.winFilteredItemsChanged();
            return;
        }
        var scored = [];
        for (var i = 0; i < root.winAllItems.length; i++) {
            var it = root.winAllItems[i];
            if (!it) continue;
            var ok = true;
            var score = 0;
            var titleClean = root.cleanText(it.title || "");
            var appClean = root.cleanText(it.appName || "");
            for (var t = 0; t < tokens.length; t++) {
                var tok = tokens[t];
                if (titleClean.indexOf(tok) === 0) score += 1000;
                else if (titleClean.indexOf(tok) !== -1) score += 500;
                else if (appClean.indexOf(tok) === 0) score += 400;
                else if (appClean.indexOf(tok) !== -1) score += 250;
                else if (it.cleanHay.indexOf(tok) !== -1) score += 100;
                else { ok = false; break; }
            }
            if (ok) scored.push({ item: it, score: score, fh: it.focusHistoryID });
        }
        scored.sort(function(a, b) {
            if (b.score !== a.score) return b.score - a.score;
            return a.fh - b.fh;
        });
        root.winFilteredItems = scored.map(function(s) { return s.item; });
        root.winSelectedIndex = preserveIndex
            ? Math.max(0, Math.min(prevIdx, root.winFilteredItems.length - 1))
            : 0;
        root.winFilteredItemsChanged();
    }

    function winFocusSelected() {
        if (root.winFilteredItems.length === 0) return;
        var idx = Math.max(0, Math.min(root.winSelectedIndex, root.winFilteredItems.length - 1));
        var item = root.winFilteredItems[idx];
        if (!item || !item.address) return;
        Hyprland.dispatch('hl.dsp.focus({window="address:' + item.address + '"})');
        root.hide();
    }

    function winCloseSelected() {
        if (root.winFilteredItems.length === 0) return;
        var idx = Math.max(0, Math.min(root.winSelectedIndex, root.winFilteredItems.length - 1));
        var item = root.winFilteredItems[idx];
        if (!item || !item.address) return;
        Hyprland.dispatch('hl.dsp.window.close({window="address:' + item.address + '"})');
        var targetAddr = item.address;
        root.winAllItems = root.winAllItems.filter(function(w) { return w.address !== targetAddr; });
        root.winFilteredItems = root.winFilteredItems.filter(function(w) { return w.address !== targetAddr; });
        if (root.winSelectedIndex >= root.winFilteredItems.length) {
            root.winSelectedIndex = Math.max(0, root.winFilteredItems.length - 1);
        }
        root.winFilteredItemsChanged();
    }

    function winMoveToCurrentWsSelected() {
        if (root.winFilteredItems.length === 0) return;
        var idx = Math.max(0, Math.min(root.winSelectedIndex, root.winFilteredItems.length - 1));
        var item = root.winFilteredItems[idx];
        if (!item || !item.address) return;
        var activeWs = (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id > 0)
            ? Hyprland.focusedWorkspace.id
            : HyprlandEvents.getActiveWorkspaceId(resolveFocusedScreen(), 1);
        Hyprland.dispatch('hl.dsp.window.move({workspace=' + activeWs + ',window="address:' + item.address + '"})');
        Hyprland.dispatch('hl.dsp.focus({window="address:' + item.address + '"})');
        root.hide();
    }

    function showWindows(prefill) {
        if (!shell) return;
        if (!AppService.enable_window_switcher) return;
        var prefix = (AppService.window_switcher_prefix === "w:") ? "w:" : "@";
        var focused = resolveFocusedScreen();
        if (shell.active && !shell.isClosing && root._ownsShell) {
            if (isDifferentMonitor(focused)) {
                migrateToMonitor(focused);
            }
            if (root.activeMode === "windows") {
                hide();
                return;
            }
            var stripped = root._stripActiveModePrefix(shell.searchInput.text);
            shell.searchInput.text = prefix + stripped;
            shell.searchInput.cursorPosition = shell.searchInput.text.length;
            return;
        }
        var text = (typeof prefill === "string" && prefill !== "") ? (prefix + prefill) : prefix;
        show(text);
    }

    function showFiles(prefill) {
        if (!shell) return;
        if (!AppService.enable_file_search) return;
        var pathText = (typeof prefill === "string" && prefill.trim() !== "")
            ? MatchUtils.shortenHomePath(prefill.trim(), AppService.homeDir)
            : "~/";
        if (!pathText.startsWith("/") && !pathText.startsWith("~")) {
            pathText = "~/" + pathText;
        }
        var focused = resolveFocusedScreen();
        if (shell.active && !shell.isClosing && root._ownsShell) {
            if (isDifferentMonitor(focused)) {
                migrateToMonitor(focused);
            }
            if (root.activeMode === "files" && (typeof prefill !== "string" || prefill.trim() === "")) {
                hide();
                return;
            }
            shell.searchInput.text = pathText;
            shell.searchInput.cursorPosition = pathText.length;
            return;
        }
        show(pathText);
    }

    // ── Estado File Search ────────────────────────────────────────────────────
    property var    fileFilteredItems: []
    property int    fileSelectedIndex: 0
    property int    fileHoveredIndex: -1
    property string _activeFileHighlightQuery: ""
    property bool   _fileIsRecursive: false
    property string _fileListCacheDir: ""
    property bool   _fileListCacheHidden: false
    property var    _fileListCacheEntries: []
    property string _fileCurrentDir: ""
    property string _filePendingNamePrefix: ""
    property string _filePendingRecursiveBase: ""
    property string _filePendingRecursiveTerm: ""
    property int    _fileListEpoch: 0
    property int    _fileSearchEpoch: 0

    function _parseFileQuery(rawQuery) {
        var home = AppService.homeDir || Quickshell.env("HOME") || "/";
        home = String(home).replace(/\/+$/, "");
        if (home === "") home = "/";

        var txt = String(rawQuery || "");
        var expanded = txt;
        if (txt === "~") {
            expanded = home;
        } else if (txt.startsWith("~/")) {
            expanded = home + txt.slice(1);
        } else if (txt.startsWith("~ ")) {
            expanded = home + "/ " + txt.slice(2);
        } else if (txt.startsWith("~")) {
            expanded = home + "/" + txt.slice(1);
        }

        // Sólo activar búsqueda recursiva si hay espacio tras un directorio terminado en '/'
        // (no dividir nombres de carpetas que contienen espacios, ej. ~/Grabaciones de pantalla/)
        var wsMatch = expanded.match(/^(.+?\/)\s+(.*)$/);
        if (wsMatch) {
            var baseDir = wsMatch[1].replace(/\/+$/, "") || "/";
            var term = wsMatch[2].trim();
            if (term !== "") {
                return { isRecursive: true, baseDir: baseDir, searchTerm: term, dirPath: baseDir, namePrefix: "" };
            }
            return { isRecursive: false, baseDir: baseDir, searchTerm: "", dirPath: baseDir, namePrefix: "" };
        }

        if (txt === "~" || expanded === home || expanded.endsWith("/")) {
            var cleanDir = expanded.replace(/\/+$/, "") || "/";
            return { isRecursive: false, baseDir: cleanDir, searchTerm: "", dirPath: cleanDir, namePrefix: "" };
        }

        var lastSlash = expanded.lastIndexOf("/");
        var dirPath = lastSlash > 0 ? expanded.slice(0, lastSlash) : "/";
        var namePrefix = lastSlash >= 0 ? expanded.slice(lastSlash + 1) : expanded;
        return { isRecursive: false, baseDir: dirPath, searchTerm: "", dirPath: dirPath, namePrefix: namePrefix };
    }

    function _applySingleLevelFileFilter(entries, namePrefix) {
        var maxRes = Math.max(20, Math.min(200, AppService.file_search_max_results));
        var pfxLower = (namePrefix || "").toLowerCase();
        var filtered = [];
        for (var i = 0; i < entries.length; i++) {
            var e = entries[i];
            if (!e) continue;
            if (pfxLower === "" || e.name.toLowerCase().indexOf(pfxLower) === 0) {
                filtered.push(e);
            }
        }
        filtered.sort(function(a, b) {
            if (a.isDir !== b.isDir) return a.isDir ? -1 : 1;
            if (namePrefix !== "") {
                var aExact = a.name.indexOf(namePrefix) === 0;
                var bExact = b.name.indexOf(namePrefix) === 0;
                if (aExact !== bExact) return aExact ? -1 : 1;
            }
            var cmp = a.name.localeCompare(b.name, undefined, { sensitivity: "base", numeric: true });
            return cmp !== 0 ? cmp : a.name.localeCompare(b.name);
        });
        if (filtered.length > maxRes) filtered = filtered.slice(0, maxRes);
        root._activeFileHighlightQuery = namePrefix || "";
        root._fileIsRecursive = false;
        root.fileHoveredIndex = -1;
        root.fileFilteredItems = filtered;
        root.fileSelectedIndex = 0;
        root.fileFilteredItemsChanged();
    }

    function fileSearchQuery(rawQuery) {
        if (resultsList) resultsList.mouseNavActive = false;
        var parsed = root._parseFileQuery(rawQuery);
        root._fileCurrentDir = parsed.dirPath;

        if (parsed.isRecursive) {
            root._fileIsRecursive = true;
            root._filePendingRecursiveBase = parsed.baseDir;
            root._filePendingRecursiveTerm = parsed.searchTerm;
            root._fileListEpoch++;
            root._fileSearchEpoch++;
            root.emptyStateSticky = false;
            root.fileFilteredItems = [];
            root.fileSelectedIndex = 0;
            root.fileFilteredItemsChanged();
            if (fileListProc.running) fileListProc.running = false;
            if (fileSearchProc.running) fileSearchProc.running = false;
            if (shell && root._ownsShell) shell.loading = true;
            fileRecursiveDebounce.restart();
            return;
        }

        fileRecursiveDebounce.stop();
        root._fileIsRecursive = false;
        root.emptyStateSticky = false;
        root._fileSearchEpoch++;
        if (fileSearchProc.running) fileSearchProc.running = false;
        if (shell && root._ownsShell) shell.loading = false;

        var wantHidden = AppService.file_search_show_hidden || parsed.namePrefix.startsWith(".");
        root._filePendingNamePrefix = parsed.namePrefix;
        if (root._fileListCacheDir === parsed.dirPath && root._fileListCacheHidden === wantHidden && root._fileListCacheEntries.length > 0) {
            root._applySingleLevelFileFilter(root._fileListCacheEntries, parsed.namePrefix);
            return;
        }

        root._fileListEpoch++;
        fileListProc.reqEpoch = root._fileListEpoch;
        fileListProc.targetDir = parsed.dirPath;
        fileListProc.wantHidden = wantHidden;
        fileListProc.namePrefix = parsed.namePrefix;
        fileListProc.running = false;
        fileListProc.command = ["ls", wantHidden ? "-1ApL" : "-1pL", "--", parsed.dirPath];
        fileListProc.running = true;
    }

    function fileOpenSelected(forceXdgOpen) {
        if (root.fileFilteredItems.length === 0) return;
        var idx = Math.max(0, Math.min(root.fileSelectedIndex, root.fileFilteredItems.length - 1));
        var item = root.fileFilteredItems[idx];
        if (!item || !item.fullPath) return;
        if (item.isDir && !forceXdgOpen) {
            var shortPath = MatchUtils.shortenHomePath(item.fullPath, AppService.homeDir);
            if (!shortPath.endsWith("/")) shortPath += "/";
            if (shell && shell.searchInput) {
                shell.searchInput.text = shortPath;
                shell.searchInput.cursorPosition = shortPath.length;
                shell.searchInput.forceActiveFocus();
            }
            return;
        }
        if (typeof DependencyService !== "undefined" && !DependencyService.require("xdg-open", "Launcher")) {
            return;
        }
        Quickshell.execDetached(["xdg-open", item.fullPath]);
        root.hide();
    }

    function fileAutocompleteSelected() {
        if (root.fileFilteredItems.length === 0 || !shell) return;
        var idx = Math.max(0, Math.min(root.fileSelectedIndex, root.fileFilteredItems.length - 1));
        var item = root.fileFilteredItems[idx];
        if (!item || !item.fullPath) return;
        if (item.isDir) {
            var shortPath = MatchUtils.shortenHomePath(item.fullPath, AppService.homeDir);
            if (!shortPath.endsWith("/")) shortPath += "/";
            shell.searchInput.text = shortPath;
            shell.searchInput.cursorPosition = shortPath.length;
        }
    }

    function fileNavigateParent() {
        if (!shell || root.activeMode !== "files") return;
        var cur = root._fileCurrentDir || "";
        if (!cur || cur === "/") return;
        var idx = cur.lastIndexOf("/");
        var parentDir = idx > 0 ? cur.slice(0, idx) : "/";
        var shortParent = MatchUtils.shortenHomePath(parentDir, AppService.homeDir);
        if (!shortParent.endsWith("/")) shortParent += "/";
        shell.searchInput.text = shortParent;
        shell.searchInput.cursorPosition = shortParent.length;
    }

    function fileCopyPathSelected() {
        if (root.fileFilteredItems.length === 0) return;
        var idx = Math.max(0, Math.min(root.fileSelectedIndex, root.fileFilteredItems.length - 1));
        var item = root.fileFilteredItems[idx];
        if (!item || !item.fullPath) return;
        if (typeof DependencyService !== "undefined" && !DependencyService.require("wl-copy", "Clipboard")) {
            root.hide();
            return;
        }
        Quickshell.execDetached(["wl-copy", "--", item.fullPath]);
        root.hide();
    }

    function _handleFileBackspace() {
        if (!shell || !shell.searchInput) return false;
        var inp = shell.searchInput;
        var txt = inp.text || "";
        if (inp.selectionStart !== inp.selectionEnd || inp.cursorPosition !== txt.length) {
            return false;
        }
        if (txt === "~/" || txt === "~" || txt === "/") {
            inp.text = "";
            inp.cursorPosition = 0;
            return true;
        }
        if (txt.endsWith("/") && txt.length > 1) {
            var trimmed = txt.slice(0, -1);
            var prevSlash = trimmed.lastIndexOf("/");
            if (prevSlash >= 0) {
                var nextPath = trimmed.slice(0, prevSlash + 1);
                inp.text = nextPath;
                inp.cursorPosition = nextPath.length;
                return true;
            }
        }
        return false;
    }

    function _encodeFileUrl(path) {
        if (!path) return "";
        return "file://" + encodeURI(String(path)).replace(/#/g, "%23").replace(/\?/g, "%3F");
    }

    readonly property var _activeFilePreviewItem: {
        if (root.activeMode !== "files" || !root._ownsShell) return null;
        var idx = root.fileHoveredIndex >= 0 ? root.fileHoveredIndex : root.fileSelectedIndex;
        if (idx < 0 || idx >= root.fileFilteredItems.length) return null;
        return root.fileFilteredItems[idx];
    }

    readonly property string filePreviewImagePath: {
        var it = root._activeFilePreviewItem;
        if (!it || it.isDir || !it.fullPath) return "";
        return MatchUtils.isImageFileName(it.name || it.fullPath) ? it.fullPath : "";
    }

    Timer {
        id: fileRecursiveDebounce
        interval: 100
        repeat: false
        onTriggered: {
            if (!root._sessionOpen || root.activeMode !== "files" || !root._ownsShell) {
                if (shell && root._ownsShell) shell.loading = false;
                return;
            }
            var baseDir = root._filePendingRecursiveBase;
            var term = root._filePendingRecursiveTerm;
            if (!baseDir || !term) {
                if (shell && root._ownsShell) shell.loading = false;
                return;
            }
            var tokens = term.split(/\s+/).filter(function(t) { return t.length > 0; });
            if (tokens.length === 0) {
                if (shell && root._ownsShell) shell.loading = false;
                return;
            }
            var maxDepth = Math.max(1, Math.min(8, AppService.file_search_max_depth));
            var maxRes = Math.max(20, Math.min(200, AppService.file_search_max_results));
            var showHidden = AppService.file_search_show_hidden || tokens[0].startsWith(".");

            root._fileSearchEpoch++;
            fileSearchProc.running = false;
            fileSearchProc.reqEpoch = root._fileSearchEpoch;
            fileSearchProc.searchTerm = term;
            fileSearchProc.tokensLower = tokens.map(function(t) { return t.toLowerCase(); });
            fileSearchProc.maxRes = maxRes;

            if (typeof DependencyService === "undefined" || DependencyService.has("fd")) {
                fileSearchProc.usingFind = false;
                var args = [
                    "fd", "--color", "never", "--absolute-path",
                    "--fixed-strings", "--ignore-case",
                    "--max-depth", String(maxDepth),
                    "--max-results", String(maxRes)
                ];
                if (tokens.length > 1) args.push("--full-path");
                if (showHidden) args.push("--hidden");
                args.push("--", tokens[0], baseDir);
                fileSearchProc.command = args;
            } else {
                fileSearchProc.usingFind = true;
                var fArgs = ["find", baseDir, "-mindepth", "1", "-maxdepth", String(maxDepth)];
                if (!showHidden) fArgs.push("-not", "-path", "*/.*");
                fArgs.push("-iname", "*" + tokens[0] + "*", "-printf", "%y\\t%p\\n");
                fileSearchProc.command = fArgs;
            }
            fileSearchProc.running = true;
        }
    }

    Process {
        id: fileListProc
        property int reqEpoch: 0
        property string targetDir: ""
        property bool wantHidden: false
        property string namePrefix: ""
        property var _buf: []
        running: false

        onStarted: _buf = []

        stdout: SplitParser {
            onRead: (line) => {
                if (!line || fileListProc.reqEpoch !== root._fileListEpoch) return;
                var raw = line.replace(/\r$/, "");
                if (raw === "" || raw === "./" || raw === "../") return;
                var isDir = raw.endsWith("/");
                var name = isDir ? raw.slice(0, -1) : raw;
                if (!name) return;
                var dir = fileListProc.targetDir;
                var fullPath = (dir === "/") ? ("/" + name) : (dir + "/" + name);
                fileListProc._buf.push({
                    isFile: true,
                    isDir: isDir,
                    name: name,
                    fullPath: fullPath,
                    parentPath: dir
                });
            }
        }

        onExited: (code, status) => {
            if (fileListProc.reqEpoch !== root._fileListEpoch || root.activeMode !== "files") {
                _buf = [];
                return;
            }
            if (code !== 0 && _buf.length === 0) {
                root._fileListCacheDir = "";
                root._fileListCacheEntries = [];
                root.fileFilteredItems = [];
                root.fileSelectedIndex = 0;
                root.fileFilteredItemsChanged();
                return;
            }
            var entries = _buf.slice();
            _buf = [];
            root._fileListCacheDir = fileListProc.targetDir;
            root._fileListCacheHidden = fileListProc.wantHidden;
            root._fileListCacheEntries = entries;
            root._applySingleLevelFileFilter(entries, root._filePendingNamePrefix);
        }
    }

    Process {
        id: fileSearchProc
        property int reqEpoch: 0
        property string searchTerm: ""
        property var tokensLower: []
        property int maxRes: 80
        property bool usingFind: false
        property var _buf: []
        running: false

        onStarted: _buf = []

        stdout: SplitParser {
            onRead: (line) => {
                if (!line || fileSearchProc.reqEpoch !== root._fileSearchEpoch) return;
                if (fileSearchProc._buf.length >= fileSearchProc.maxRes) {
                    if (fileSearchProc.usingFind) fileSearchProc.running = false;
                    return;
                }
                var raw = line.replace(/\r$/, "");
                if (raw === "") return;
                var isDir = false;
                var fullPath = raw;
                if (fileSearchProc.usingFind) {
                    var tab = raw.indexOf("\t");
                    if (tab < 0) return;
                    var fType = raw.slice(0, tab);
                    fullPath = raw.slice(tab + 1);
                    isDir = (fType === "d");
                } else {
                    isDir = raw.endsWith("/");
                    fullPath = isDir ? raw.slice(0, -1) : raw;
                }
                if (!fullPath) return;
                var slash = fullPath.lastIndexOf("/");
                var name = slash >= 0 ? fullPath.slice(slash + 1) : fullPath;
                var parentPath = slash > 0 ? fullPath.slice(0, slash) : "/";

                if (fileSearchProc.tokensLower.length > 1) {
                    var hay = (name + " " + parentPath).toLowerCase();
                    for (var t = 0; t < fileSearchProc.tokensLower.length; t++) {
                        if (hay.indexOf(fileSearchProc.tokensLower[t]) === -1) return;
                    }
                }

                fileSearchProc._buf.push({
                    isFile: true,
                    isDir: isDir,
                    name: name,
                    fullPath: fullPath,
                    parentPath: parentPath
                });
            }
        }

        onExited: (code, status) => {
            if (shell && root._ownsShell) shell.loading = false;
            if (code === 127 || code === 126) {
                if (typeof DependencyService !== "undefined")
                    DependencyService.reportMissing(fileSearchProc.usingFind ? "find" : "fd", "Files");
            }
            if (fileSearchProc.reqEpoch !== root._fileSearchEpoch || root.activeMode !== "files") {
                _buf = [];
                return;
            }
            var res = _buf.slice();
            _buf = [];
            var firstTok = (fileSearchProc.tokensLower.length > 0) ? fileSearchProc.tokensLower[0] : "";
            res.sort(function(a, b) {
                var aName = a.name.toLowerCase();
                var bName = b.name.toLowerCase();
                var aPrefix = firstTok !== "" && aName.indexOf(firstTok) === 0;
                var bPrefix = firstTok !== "" && bName.indexOf(firstTok) === 0;
                if (aPrefix !== bPrefix) return aPrefix ? -1 : 1;
                var aInName = firstTok !== "" && aName.indexOf(firstTok) !== -1;
                var bInName = firstTok !== "" && bName.indexOf(firstTok) !== -1;
                if (aInName !== bInName) return aInName ? -1 : 1;
                if (a.isDir !== b.isDir) return a.isDir ? -1 : 1;
                var cmp = a.name.localeCompare(b.name, undefined, { sensitivity: "base", numeric: true });
                return cmp !== 0 ? cmp : a.fullPath.localeCompare(b.fullPath);
            });
            root._activeFileHighlightQuery = fileSearchProc.searchTerm;
            root._fileIsRecursive = true;
            root.fileHoveredIndex = -1;
            root.fileFilteredItems = res;
            root.fileSelectedIndex = 0;
            root.fileFilteredItemsChanged();
        }
    }

    // ── Estado Clipboard ──────────────────────────────────────────────────────
    property var  clipRawHistItems:  []
    property var  clipAllItems:      []
    property var  clipFilteredItems: []
    property int  clipSelectedIndex: 0
    property int  clipHoveredIndex:  -1
    property bool _clipPendingRestart: false
    property bool _clipPreviewDirty: false
    property bool _clipPreviewReady: false
    property string _activeClipQuery: ""
    property var  _clipTextCache: ({})
    property int  _clipDecodeSeq: 0

    property string activePreviewMode: "image"
    property string activePreviewSource: ""
    property string activePreviewText: ""
    property string activePreviewTitle: ""
    property string activePreviewSubtitle: ""
    property color  activePreviewColor: "transparent"

    readonly property var _activeClipPreviewItem: {
        if (!root.clipMode || !root._ownsShell) return null;
        var idx = root.clipHoveredIndex >= 0 ? root.clipHoveredIndex : root.clipSelectedIndex;
        if (idx < 0 || idx >= root.clipFilteredItems.length) return null;
        return root.clipFilteredItems[idx];
    }

    readonly property string clipPreviewImagePath: {
        var it = root._activeClipPreviewItem;
        return (it && it.isImage) ? it.imgPath : "";
    }

    function _clearPreviewState() {
        root.activePreviewMode = "image";
        root.activePreviewSource = "";
        root.activePreviewText = "";
        root.activePreviewTitle = "";
        root.activePreviewSubtitle = "";
        root.activePreviewColor = "transparent";
        if (clipPreviewDecoder.running) clipPreviewDecoder.running = false;
        if (clipTextPreviewDecoder.running) clipTextPreviewDecoder.running = false;
    }

    function _updateClipPreview() {
        var it = root._activeClipPreviewItem;
        if (!it || !root.clipMode || !root._ownsShell) {
            root._clearPreviewState();
            return;
        }
        if (it.isImage) {
            root.activePreviewMode = "image";
            root.activePreviewText = "";
            root.activePreviewTitle = "";
            root.activePreviewSubtitle = "";
            root.activePreviewColor = "transparent";
            if (clipTextPreviewDecoder.running) clipTextPreviewDecoder.running = false;
            if (root.activePreviewSource !== ("file://" + it.imgPath)) {
                root.activePreviewSource = "";
            }
            clipPreviewDecoder.decode(it.clipId, it.imgPath);
            return;
        }
        if (clipPreviewDecoder.running) clipPreviewDecoder.running = false;
        root.activePreviewSource = "";

        if (AppService.clipboard_color_swatch && it.colorInfo) {
            if (clipTextPreviewDecoder.running) clipTextPreviewDecoder.running = false;
            root.activePreviewMode = "color";
            root.activePreviewText = "";
            root.activePreviewColor = it.colorInfo.colorStr;
            root.activePreviewTitle = it.colorInfo.hex || "";
            root.activePreviewSubtitle = it.colorInfo.rgbText || "";
            return;
        }
        root.activePreviewColor = "transparent";

        if (!AppService.clipboard_text_preview) {
            if (clipTextPreviewDecoder.running) clipTextPreviewDecoder.running = false;
            root.activePreviewText = "";
            root.activePreviewTitle = "";
            root.activePreviewSubtitle = "";
            return;
        }

        if (it.isPinned) {
            if (clipTextPreviewDecoder.running) clipTextPreviewDecoder.running = false;
            var raw = it.rawText || "";
            var isLongOrMulti = raw.indexOf("\n") !== -1 || raw.length > 70;
            if (!isLongOrMulti) {
                root.activePreviewText = "";
                root.activePreviewTitle = "";
                root.activePreviewSubtitle = "";
                return;
            }
            var lines = raw.split("\n").length;
            var chars = raw.length;
            root.activePreviewMode = "text";
            root.activePreviewText = raw.slice(0, 4096);
            root.activePreviewTitle = I18n.t("launcher.clipboard.pinned_badge", "Fijado");
            root.activePreviewSubtitle = I18n.t("launcher.clipboard.lines_meta", "%1 líneas")
                .replace("%1", String(lines)) + "  ·  " + String(chars);
            return;
        }

        var rawHist = it.rawText || "";
        var needsTextPreview = rawHist.indexOf("\n") !== -1 || rawHist.length > 70 || Boolean(it.isTruncated);
        if (!needsTextPreview || !it.clipId) {
            if (clipTextPreviewDecoder.running) clipTextPreviewDecoder.running = false;
            root.activePreviewText = "";
            root.activePreviewTitle = "";
            root.activePreviewSubtitle = "";
            return;
        }

        var cached = root._clipTextCache ? root._clipTextCache[it.clipId] : null;
        if (cached) {
            if (cached.lineCount > 1 || cached.charCount > 70) {
                root.activePreviewMode = "text";
                root.activePreviewText = cached.previewText;
                root.activePreviewTitle = "";
                root.activePreviewSubtitle = I18n.t("launcher.clipboard.lines_meta", "%1 líneas")
                    .replace("%1", String(cached.lineCount))
                    + "  ·  " + String(cached.charCount) + (cached.truncated ? "+" : "");
            } else {
                root.activePreviewText = "";
                root.activePreviewTitle = "";
                root.activePreviewSubtitle = "";
            }
            return;
        }

        root.activePreviewText = "";
        root.activePreviewTitle = "";
        root.activePreviewSubtitle = "";
        clipTextPreviewDecoder.decode(it.clipId, it.value);
    }

    on_ActiveClipPreviewItemChanged: _updateClipPreview()

    Timer {
        id: clipCooldownTimer
        interval: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 350 : 0
        repeat: false
        onTriggered: {
            if (root.clipMode) root._clipPreviewReady = true;
        }
    }

    Timer {
        id: directPasteTimer
        interval: 80
        repeat: false
        onTriggered: {
            if (typeof DependencyService !== "undefined" && DependencyService.has("wtype")) {
                Quickshell.execDetached(["wtype", "-M", "ctrl", "-k", "v", "-m", "ctrl"]);
            }
        }
    }

    function _rebuildClipboardMergedList(preserveIndex) {
        var pins = AppService.clipboardPins || [];
        var merged = [];
        var checkSwatch = AppService.clipboard_color_swatch;
        for (var i = 0; i < pins.length; i++) {
            var p = pins[i];
            if (!p || !p.text) continue;
            var raw = String(p.text);
            var disp = (p.display && p.display !== "")
                ? p.display
                : raw.replace(/[\r\n]+/g, " ").trim();
            if (disp.length > 240) disp = disp.slice(0, 240) + "…";
            var cInfo = checkSwatch ? MatchUtils.parseCssColor(raw) : null;
            merged.push({
                isPinned: true,
                isImage: false,
                clipId: "",
                clipExt: "",
                imgPath: "",
                display: disp,
                meta: disp,
                rawText: raw,
                isTruncated: false,
                colorInfo: cInfo,
                cleanHay: root.cleanText(raw.length > 512 ? raw.slice(0, 512) : raw),
                value: raw
            });
        }
        var hist = root.clipRawHistItems || [];
        for (var j = 0; j < hist.length; j++) {
            var h = hist[j];
            if (!h) continue;
            h.colorInfo = (checkSwatch && !h.isImage) ? MatchUtils.parseCssColor(h.rawText || h.display) : null;
            merged.push(h);
        }
        root.clipAllItems = merged;
        if (root.clipMode && shell) {
            var q = shell.searchInput.text.startsWith(":") ? shell.searchInput.text.slice(1) : "";
            root.clipFilterItems(q, preserveIndex);
        }
    }

    onActiveModeChanged: {
        if (activeMode !== "emoji") emptyStateSticky = false;
        if (activeMode === "clipboard") {
            clipSelectedIndex = 0;
            clipHoveredIndex = -1;
            _clipPreviewReady = false;
            clipCooldownTimer.restart();
            _rebuildClipboardMergedList(false);
            if (clipListProc.running) {
                clipListProc.running = false;
                _clipPendingRestart = true;
            } else {
                _clipPendingRestart = false;
                clipListProc.running = true;
            }
        } else {
            clipCooldownTimer.stop();
            _clipPreviewReady = false;
            _clearPreviewState();
            if (clipPinDecoderProc.running) clipPinDecoderProc.running = false;
        }

        if (activeMode === "windows") {
            winSelectedIndex = 0;
            if (typeof Hyprland.refreshToplevels === "function") Hyprland.refreshToplevels();
            if (typeof OverviewState !== "undefined") OverviewState.refreshClients();
            winRebuildItems();
            var wq = shell ? _windowQueryFromText(shell.searchInput.text) : "";
            winFilterItems(wq, false);
        }

        if (activeMode !== "files") {
            fileRecursiveDebounce.stop();
            root.fileHoveredIndex = -1;
            root._fileListEpoch++;
            root._fileSearchEpoch++;
            if (fileListProc.running) fileListProc.running = false;
            if (fileSearchProc.running) fileSearchProc.running = false;
            if (shell && root._ownsShell) shell.loading = false;
        } else {
            fileSelectedIndex = 0;
            fileHoveredIndex = -1;
        }

        if (activeMode === "apps" && AppService.focus_or_launch) {
            root._rebuildRunningAppWindows();
        }
    }

    // ── Config clipboard ──────────────────────────────────────────────────────
    // AppService (singleton) lee applauncher.conf y expone previewPosition,
    // previewWidth, previewHeight, showShortcutHint. Acá solo bindeamos.
    QtObject {
        id: _clipConf
        readonly property string previewPosition:  AppService.preview_position
        readonly property int    previewWidth:     AppService.preview_width
        readonly property int    previewHeight:    AppService.preview_height
        readonly property bool   showShortcutHint: AppService.show_shortcut_hint
    }

    // ── Helpers clipboard ─────────────────────────────────────────────────────
    readonly property int clipRowH: 44

    function formatImageMeta(meta) {
        var s = String(meta || "").trim()
        if (s.slice(0,2)  === "[[") s = s.slice(2).trim()
        if (s.slice(-2)   === "]]") s = s.slice(0,-2).trim()
        if (s.slice(0,11) === "binary data") s = s.slice(11).trim()
        return s || "imagen"
    }

    function clipFilterItems(query, preserveIndex) {
        var prevIdx = clipSelectedIndex;
        clipHoveredIndex = -1
        if (resultsList) {
            resultsList.mouseNavActive = false
        }
        var trimmed = query ? query.trim() : "";
        root._activeClipQuery = trimmed;
        if (trimmed === "") {
            clipFilteredItems = clipAllItems.slice()
            clipSelectedIndex = preserveIndex
                ? Math.max(0, Math.min(prevIdx, clipFilteredItems.length - 1))
                : 0
            clipFilteredItemsChanged()
            return
        }
        var q = cleanText(query)
        var tokens = q.split(/\s+/).filter(t => t.length > 0)
        if (tokens.length === 0) {
            clipFilteredItems = []
            clipSelectedIndex = 0
            clipFilteredItemsChanged()
            return
        }
        var res = []
        for (var i = 0; i < clipAllItems.length; i++) {
            var it = clipAllItems[i]
            var hay = (it && it.cleanHay !== undefined) ? it.cleanHay : cleanText(it.display + " " + it.meta)
            var ok = true
            for (var t = 0; t < tokens.length; t++)
                if (hay.indexOf(tokens[t]) === -1) { ok = false; break }
            if (ok) res.push(it)
        }
        clipFilteredItems = res
        clipSelectedIndex = preserveIndex
            ? Math.max(0, Math.min(prevIdx, clipFilteredItems.length - 1))
            : 0
        clipFilteredItemsChanged()
    }

    function clipLaunchSelected(forcePaste) {
        if (clipFilteredItems.length === 0) return
        var idx  = Math.max(0, Math.min(clipSelectedIndex, clipFilteredItems.length - 1))
        var item = clipFilteredItems[idx]
        if (!item) return

        var shouldPaste = (forcePaste === true) || AppService.clipboard_direct_paste
        if (typeof DependencyService !== "undefined") {
            if (!item.isPinned && !DependencyService.require("cliphist", "Clipboard"))
                return
            if (!DependencyService.require("wl-copy", "Clipboard"))
                return
        }
        if (item.isPinned) {
            Quickshell.execDetached(["wl-copy", "--", item.rawText || item.value || ""])
        } else {
            var cid = item.clipId || root._extractClipId(item.value)
            Quickshell.execDetached(["/bin/sh", "-c",
                'cliphist decode "$0" | wl-copy', cid])
        }
        root.hide()
        if (shouldPaste && typeof DependencyService !== "undefined") {
            if (DependencyService.has("wtype")) {
                directPasteTimer.restart()
            } else if (forcePaste === true) {
                DependencyService.reportMissing("wtype", "Clipboard")
            }
        }
    }

    function clipTogglePinSelected() {
        if (!root.clipMode || clipFilteredItems.length === 0) return
        var idx = Math.max(0, Math.min(clipSelectedIndex, clipFilteredItems.length - 1))
        var item = clipFilteredItems[idx]
        if (!item || item.isImage) return
        if (item.isPinned) {
            AppService.toggleClipboardPin(item.rawText)
            return
        }
        var cached = (item.clipId && root._clipTextCache) ? root._clipTextCache[item.clipId] : null
        if (cached && !cached.truncated && cached.fullText) {
            AppService.toggleClipboardPin(cached.fullText)
            return
        }
        var raw = item.rawText || ""
        if (!item.isTruncated && raw.length <= 240 && !raw.endsWith("…")) {
            AppService.toggleClipboardPin(raw)
            return
        }
        if (typeof DependencyService !== "undefined" && !DependencyService.require("cliphist", "Clipboard"))
            return
        clipPinDecoderProc.decodeAndPin(item.value)
    }

    function clipDeleteSelected() {
        if (clipFilteredItems.length === 0) return
        var idx = Math.max(0, Math.min(clipSelectedIndex, clipFilteredItems.length - 1))
        var item = clipFilteredItems[idx]
        if (!item) return

        if (item.isPinned) {
            AppService.removeClipboardPin(item.rawText)
            return
        }
        if (typeof DependencyService !== "undefined" && !DependencyService.require("cliphist", "Clipboard"))
            return
        if (item.isImage && item.imgPath) {
            Quickshell.execDetached(["rm", "-f", item.imgPath])
        }
        Quickshell.execDetached(["/bin/sh", "-c",
            "printf '%s\\n' \"$0\" | cliphist delete", item.value])
        var removedId = item.clipId
        var removedVal = item.value
        root.clipRawHistItems = (root.clipRawHistItems || []).filter(function(it) {
            return !(it.clipId === removedId && it.value === removedVal)
        })
        if (removedId && root._clipTextCache && root._clipTextCache[removedId]) {
            var copy = Object.assign({}, root._clipTextCache)
            delete copy[removedId]
            root._clipTextCache = copy
        }
        root._rebuildClipboardMergedList(true)
    }

    function clipWipeAll() {
        if (typeof DependencyService !== "undefined" && !DependencyService.require("cliphist", "Clipboard"))
            return
        Quickshell.execDetached(["rm", "-rf", root._clipPreviewDir])
        Quickshell.execDetached(["cliphist", "wipe"])
        root.clipRawHistItems = []
        root._clipTextCache = ({})
        root._rebuildClipboardMergedList(false)
    }

    // ── Estado Emojis ─────────────────────────────────────────────────────────
    property int  emojiActiveCategory: 1
    property var  emojiFilteredItems:  []
    property int  emojiSelectedIndex:  0
    property var  emojiRecentList:     []
    property var  _emojiSearchIndex:   []
    readonly property string emojiRecentFile: (Quickshell.env("XDG_CACHE_HOME") || ((Quickshell.env("HOME") || "") + "/.cache")) + "/quickshell/emoji_recent.txt"

    readonly property var skinToneNames: root.emojiMode ? [
        I18n.t("emoji.skin.light", "Claro"),
        I18n.t("emoji.skin.medium_light", "Medio claro"),
        I18n.t("emoji.skin.medium", "Medio"),
        I18n.t("emoji.skin.medium_dark", "Medio oscuro"),
        I18n.t("emoji.skin.dark", "Oscuro")
    ] : []

    property real _lastEmojiSelfWriteMs: 0

    FileView {
        id: emojiRecentFileView
        path: root.emojiMode ? root.emojiRecentFile : ""
        preload: root.emojiMode
        watchChanges: root.emojiMode
        printErrors: false
        onLoaded: {
            var raw = text() || ""
            var lines = raw.split("\n")
            var list = []
            for (var i = 0; i < lines.length; i++) {
                var s = lines[i].trim().replace(/\\n/g, "").replace(/\\r/g, "")
                if (s !== "") {
                    var it = root.buildEmojiItem(s)
                    if (it && it.emoji) {
                        var exists = false
                        for (var j = 0; j < list.length; j++) {
                            if (list[j].emoji === it.emoji) { exists = true; break }
                        }
                        if (!exists && list.length < 32) {
                            list.push(it)
                        }
                    }
                }
            }
            root.emojiRecentList = list
        }
        onLoadFailed: {
            root.emojiRecentList = []
        }
        onFileChanged: {
            if (Date.now() - root._lastEmojiSelfWriteMs > 1000) {
                reload()
            }
        }
    }

    Timer {
        id: emojiUnloadTimer
        interval: 1500
        repeat: false
        onTriggered: {
            if (!root.emojiMode) {
                root._emojiSearchIndex = []
                I18n.unloadEmojiData()
            }
        }
    }

    Loader {
        id: emojiDataLoader
        active: root.emojiMode
        sourceComponent: EmojiData {}
        onLoaded: {
            root._rebuildEmojiIndex()
            if (root.emojiMode && shell && shell.searchInput) {
                root.emojiFilterItems(shell.searchInput.text.startsWith(";") ? shell.searchInput.text.slice(1) : "")
            }
        }
    }

    onEmojiModeChanged: {
        if (emojiMode) {
            emojiUnloadTimer.stop()
            I18n.ensureEmojiLoaded()
            emojiRecentFileView.reload()
            if (emojiDataLoader.item && root._emojiSearchIndex.length === 0) {
                root._rebuildEmojiIndex()
            }
            emojiSelectedIndex = 0
            selectedActionIndex = 0
            var q = (shell && shell.searchInput && shell.searchInput.text.startsWith(";")) ? shell.searchInput.text.slice(1) : ""
            emojiFilterItems(q)
        } else {
            emojiUnloadTimer.restart()
        }
    }

    Connections {
        target: I18n
        enabled: root.emojiMode
        function on_AEmojiChanged() {
            if (!root.emojiMode) return
            root._rebuildEmojiIndex()
            emojiRecentFileView.reload()
            var q = (shell && shell.searchInput && shell.searchInput.text.startsWith(";")) ? shell.searchInput.text.slice(1) : ""
            emojiFilterItems(q)
        }
        function on_FEmojiChanged() {
            if (!root.emojiMode) return
            root._rebuildEmojiIndex()
            emojiRecentFileView.reload()
            var q = (shell && shell.searchInput && shell.searchInput.text.startsWith(";")) ? shell.searchInput.text.slice(1) : ""
            emojiFilterItems(q)
        }
    }

    function cleanEmojiQuery(str) {
        if (!str) return "";
        return str.normalize("NFD")
                  .replace(/[\u0300-\u036f]/g, "")
                  .toLowerCase()
                  .replace(/[;:_]/g, " ")
                  .replace(/[.,\/#!$%\^&\*{}|=\-`~()]/g, "")
                  .trim();
    }

    function buildEmojiItem(ch) {
        if (!ch) return null
        var cleanCh = String(ch).trim().replace(/\\n/g, "").replace(/\\r/g, "")
        if (!cleanCh) return null
        var activeItems = (I18n.strings && I18n.strings.emoji && I18n.strings.emoji.items) ? I18n.strings.emoji.items : {}
        var enItems = (I18n.stringsFallback && I18n.stringsFallback.emoji && I18n.stringsFallback.emoji.items) ? I18n.stringsFallback.emoji.items : {}

        var baseEmoji = cleanCh.replace(/[\uD83C][\uDFFB-\uDFFF]/g, "")
        var entry = activeItems[cleanCh] || activeItems[baseEmoji] || enItems[cleanCh] || enItems[baseEmoji] || {}
        var trName = entry.name || (enItems[cleanCh] ? enItems[cleanCh].name : (enItems[baseEmoji] ? enItems[baseEmoji].name : "")) || ""
        var origName = entry.orig || (enItems[cleanCh] ? enItems[cleanCh].orig : (enItems[baseEmoji] ? enItems[baseEmoji].orig : "")) || ""
        var kws = Array.isArray(entry.kw) ? entry.kw : (enItems[cleanCh] && enItems[cleanCh].kw ? enItems[cleanCh].kw : (enItems[baseEmoji] && enItems[baseEmoji].kw ? enItems[baseEmoji].kw : []))
        var disp = trName ? (trName + (origName ? " :" + origName + ":" : "")) : (origName ? ":" + origName + ":" : cleanCh)
        return {
            isEmoji: true,
            emoji: cleanCh,
            name: disp,
            displayName: disp,
            translatedName: trName,
            origName: origName,
            keywords: kws,
            supportsSkinTone: (emojiDataLoader.item && emojiDataLoader.item.supportsSkinTone) ? emojiDataLoader.item.supportsSkinTone(cleanCh) : false
        }
    }

    function _rebuildEmojiIndex() {
        var ed = emojiDataLoader.item
        if (!ed || !ed.emojiByCategory) {
            root._emojiSearchIndex = []
            return
        }
        var activeItems = (I18n.strings && I18n.strings.emoji && I18n.strings.emoji.items) ? I18n.strings.emoji.items : {}
        var enItems = (I18n.stringsFallback && I18n.stringsFallback.emoji && I18n.stringsFallback.emoji.items) ? I18n.stringsFallback.emoji.items : {}
        var catKeys = ["smileys","animals","food","activities","travel","objects","symbols","flags"]
        var idx = []
        for (var c = 0; c < catKeys.length; c++) {
            var emList = ed.emojiByCategory[catKeys[c]] || []
            for (var i = 0; i < emList.length; i++) {
                var ch = emList[i]
                var entry = activeItems[ch] || enItems[ch] || {}
                var trRaw = entry.name || (enItems[ch] ? enItems[ch].name : "") || ""
                var origRaw = entry.orig || (enItems[ch] ? enItems[ch].orig : "") || ""
                var kwsRaw = Array.isArray(entry.kw) ? entry.kw : (enItems[ch] && Array.isArray(enItems[ch].kw) ? enItems[ch].kw : [])
                idx.push({
                    ch: ch,
                    item: null,
                    trNorm: cleanEmojiQuery(trRaw),
                    origNorm: cleanEmojiQuery(origRaw),
                    origLower: origRaw ? String(origRaw).toLowerCase() : "",
                    kwNorms: kwsRaw.map(cleanEmojiQuery)
                })
            }
        }
        root._emojiSearchIndex = idx
    }

    function emojiFilterItems(query) {
        if (resultsList) resultsList.mouseNavActive = false
        var ed = emojiDataLoader.item
        if (!ed) {
            emojiFilteredItems = []
            emojiSelectedIndex = 0
            emojiFilteredItemsChanged()
            return
        }
        var q = cleanEmojiQuery(query)
        if (q === "") {
            var cat = (ed.categories && emojiActiveCategory >= 0 && emojiActiveCategory < ed.categories.length)
                ? ed.categories[emojiActiveCategory]
                : null
            if (cat && cat.id === "recent") {
                emojiFilteredItems = emojiRecentList.slice()
            } else {
                var catId = cat ? cat.id : "smileys"
                var list = (ed.emojiByCategory && ed.emojiByCategory[catId]) ? ed.emojiByCategory[catId] : []
                var res = []
                for (var i = 0; i < list.length; i++) {
                    res.push(buildEmojiItem(list[i]))
                }
                emojiFilteredItems = res
            }
            emojiSelectedIndex = 0
            emojiFilteredItemsChanged()
            return
        }

        if (root._emojiSearchIndex.length === 0) {
            root._rebuildEmojiIndex()
        }

        var tokens = q.split(/\s+/).filter(t => t.length > 0)
        var scored = []
        var idx = root._emojiSearchIndex

        for (var i = 0; i < idx.length; i++) {
            var entry = idx[i]
            var trName = entry.trNorm
            var origName = entry.origNorm
            var origLower = entry.origLower
            var kws = entry.kwNorms

            var score = 0
            var match = true
            for (var t = 0; t < tokens.length; t++) {
                var tok = tokens[t]
                var tokScore = 0
                if (kws.indexOf(tok) !== -1) {
                    tokScore += 2500
                }
                if (origName === tok || origLower === tok) {
                    tokScore += 2000
                }
                if (trName === tok) {
                    tokScore += 2000
                }
                if (trName.indexOf(tok) === 0) {
                    tokScore += 1000
                } else if (trName.indexOf(tok) !== -1) {
                    tokScore += 500
                }
                if (origName.indexOf(tok) === 0) {
                    tokScore += 800
                } else if (origName.indexOf(tok) !== -1) {
                    tokScore += 400
                }
                for (var k = 0; k < kws.length; k++) {
                    if (kws[k].indexOf(tok) === 0) {
                        tokScore += 600
                    } else if (kws[k].indexOf(tok) !== -1) {
                        tokScore += 200
                    }
                }
                if (tokScore === 0) {
                    match = false
                    break
                }
                score += tokScore
            }
            if (match) {
                scored.push({ idxEntry: entry, score: score })
            }
        }
        scored.sort((a, b) => b.score - a.score)
        var limit = Math.min(scored.length, 100)
        var topItems = []
        for (var j = 0; j < limit; j++) {
            var idxEntry = scored[j].idxEntry
            if (!idxEntry.item) idxEntry.item = buildEmojiItem(idxEntry.ch)
            if (idxEntry.item) topItems.push(idxEntry.item)
        }
        emojiFilteredItems = topItems
        emojiSelectedIndex = 0
        emojiFilteredItemsChanged()
    }

    function emojiLaunchSelected(explicitEmoji) {
        if (emojiFilteredItems.length === 0) return
        var idx = Math.max(0, Math.min(emojiSelectedIndex, emojiFilteredItems.length - 1))
        var item = emojiFilteredItems[idx]
        if (!item || !item.emoji) return
        var em = item.emoji
        if (typeof explicitEmoji === "string" && explicitEmoji !== "") {
            em = explicitEmoji
        } else if (item.supportsSkinTone && selectedActionIndex >= 1 && selectedActionIndex <= 5 && emojiDataLoader.item) {
            em = emojiDataLoader.item.applySkinTone(item.emoji, emojiDataLoader.item.skinToneModifiers[selectedActionIndex - 1])
        }

        var recentItem = buildEmojiItem(em) || item
        var newRecent = [recentItem]
        for (var i = 0; i < emojiRecentList.length && newRecent.length < 32; i++) {
            if (emojiRecentList[i].emoji !== em) newRecent.push(emojiRecentList[i])
        }
        emojiRecentList = newRecent
        saveEmojiRecents()

        if (typeof DependencyService !== "undefined" && !DependencyService.require("wl-copy", "Clipboard")) {
            root.hide()
            return
        }
        Quickshell.execDetached(["wl-copy", "--", em])
        root.hide()
    }

    function saveEmojiRecents() {
        var str = emojiRecentList.map(it => it.emoji).join("\n") + "\n"
        root._lastEmojiSelfWriteMs = Date.now()
        try {
            emojiRecentFileView.setText(str)
        } catch (e) {
            Quickshell.execDetached(["/bin/sh", "-c",
                "mkdir -p \"$(dirname \"$2\")\" && printf '%s' \"$1\" > \"$2\"", "_", str, emojiRecentFile])
        }
    }

    function showEmoji(prefill) {
        if (!shell) return;
        var focused = resolveFocusedScreen();
        if (shell.active && !shell.isClosing && root._ownsShell) {
            if (isDifferentMonitor(focused)) {
                migrateToMonitor(focused);
            }
            if (root.emojiMode) {
                hide();
                return;
            }
            var stripped = root._stripActiveModePrefix(shell.searchInput.text);
            shell.searchInput.text = ";" + stripped;
            shell.searchInput.cursorPosition = shell.searchInput.text.length;
            return;
        }
        var text = (typeof prefill === "string" && prefill !== "") ? ";" + prefill : ";";
        show(text);
    }

    Component.onCompleted: {
        console.log("[AppLauncher] AppService ready:", AppService.ready, "apps:", AppService.apps.length)
    }

    Connections {
        target: AppService
        function onAppsReady() {
            if (root.active && root.activeMode === "apps" && shell) {
                root.filterApps(shell.searchInput.text)
            }
        }
        function onFrecencyVersionChanged() {
            if (root.active && root.activeMode === "apps" && shell && shell.searchInput.text === "") {
                root.filterApps("")
            }
        }
        function onEnable_frecencyChanged() {
            if (root.active && root.activeMode === "apps" && shell) root.filterApps(shell.searchInput.text)
        }
        function onShow_recent_apps_on_emptyChanged() {
            if (root.active && root.activeMode === "apps" && shell && shell.searchInput.text === "") root.filterApps("")
        }
        function onRecent_apps_countChanged() {
            if (root.active && root.activeMode === "apps" && shell && shell.searchInput.text === "") root.filterApps("")
        }
        function onFocus_or_launchChanged() {
            if (root._windowVisible) root._rebuildRunningAppWindows()
        }
        function onEnable_app_quick_actionsChanged() {
            root._actionsVersion++
        }
        function onHasDiscreteGpuChanged() {
            root._actionsVersion++
        }
        function onEnable_calculatorChanged() {
            if (root.active && root.activeMode === "apps" && shell) root.filterApps(shell.searchInput.text)
        }
        function onCalculator_triggerChanged() {
            if (root.active && root.activeMode === "apps" && shell) root.filterApps(shell.searchInput.text)
        }
        function onCalculator_positionChanged() {
            if (root.active && root.activeMode === "apps" && shell) root.rebuildFiltered()
        }
        function onEnable_bangsChanged() {
            if (root.active && root.activeMode === "apps" && shell) root.filterApps(shell.searchInput.text)
        }
        function onEnable_window_switcherChanged() {
            if (root.active && shell) {
                var txt = shell.searchInput.text
                var nextM = root.detectModeForText(txt)
                if (nextM !== root.activeMode) {
                    root.activeMode = nextM
                    root._applySearchText(txt)
                }
            }
        }
        function onWindow_switcher_prefixChanged() {
            if (root.active && shell) {
                var txt = shell.searchInput.text
                var nextM = root.detectModeForText(txt)
                if (nextM !== root.activeMode) {
                    root.activeMode = nextM
                    root._applySearchText(txt)
                }
            }
        }
        function onWindow_switcher_all_workspacesChanged() {
            if (root.active && root.activeMode === "windows" && shell) {
                root.winRebuildItems()
                root.winFilterItems(root._windowQueryFromText(shell.searchInput.text), false)
            }
        }
        function onEnable_file_searchChanged() {
            if (root.active && shell) {
                var txt = shell.searchInput.text
                var nextM = root.detectModeForText(txt)
                if (nextM !== root.activeMode) {
                    root.activeMode = nextM
                    root._applySearchText(txt)
                }
            }
        }
        function onFile_search_max_depthChanged() {
            if (root.active && root.activeMode === "files" && shell) root.fileSearchQuery(shell.searchInput.text)
        }
        function onFile_search_show_hiddenChanged() {
            if (root.active && root.activeMode === "files" && shell) {
                root._fileListCacheDir = ""
                root.fileSearchQuery(shell.searchInput.text)
            }
        }
        function onFile_search_max_resultsChanged() {
            if (root.active && root.activeMode === "files" && shell) root.fileSearchQuery(shell.searchInput.text)
        }
        function onClipboardPinsChanged() {
            root._rebuildClipboardMergedList(true)
        }
        function onClipboard_color_swatchChanged() {
            if (root.clipMode) {
                root._rebuildClipboardMergedList(true)
                root._updateClipPreview()
            }
        }
        function onClipboard_text_previewChanged() {
            if (root.clipMode) root._updateClipPreview()
        }
    }

    Connections {
        target: DockConfig
        function onPinnedAppsChanged() {
            root._actionsVersion++
        }
    }

    Connections {
        target: HyprlandEvents
        enabled: root._windowVisible
        function onWindowStructureChanged() {
            if (typeof OverviewState !== "undefined" && (AppService.focus_or_launch || root.activeMode === "windows")) {
                OverviewState.refreshClients()
            }
            if (AppService.focus_or_launch) root._rebuildRunningAppWindows()
            if (root.activeMode === "windows" && shell) {
                root.winRebuildItems()
                root.winFilterItems(root._windowQueryFromText(shell.searchInput.text), true)
            }
        }
        function onActiveWindowChanged() {
            if (root.activeMode === "windows" && shell) {
                root.winRebuildItems()
                root.winFilterItems(root._windowQueryFromText(shell.searchInput.text), true)
            }
        }
    }

    Connections {
        target: OverviewState
        enabled: root._windowVisible
        function onClientsByAddrChanged() {
            if (root.activeMode === "apps" && AppService.focus_or_launch) {
                root._rebuildRunningAppWindows()
            } else if (root.activeMode === "windows" && shell) {
                root.winRebuildItems()
                root.winFilterItems(root._windowQueryFromText(shell.searchInput.text), true)
            }
        }
    }

    Connections {
        target: I18n
        function onCurrentLanguageChanged() {
            if (root.emojiMode && shell) {
                root.emojiFilterItems(shell.searchInput.text.startsWith(";") ? shell.searchInput.text.slice(1) : "")
            }
        }
    }

    function show(prefill) {
        if (!shell) return;
        directPasteTimer.stop();
        if (AppService.enable_app_quick_actions) {
            AppService.ensureDgpuProbed();
        }
        if (AppService.focus_or_launch) {
            if (typeof OverviewState !== "undefined") OverviewState.refreshClients();
            root._rebuildRunningAppWindows();
        }
        var focused = resolveFocusedScreen();
        if (shell.active && !shell.isClosing && root._ownsShell) {
            if (isDifferentMonitor(focused)) {
                migrateToMonitor(focused);
                if (typeof prefill === "string" && prefill !== "")
                    Qt.callLater(() => { shell.searchInput.text = prefill; shell.searchInput.cursorPosition = shell.searchInput.text.length; });
                return;
            }
            if (typeof prefill === "string" && prefill !== "") {
                shell.searchInput.text = prefill;
                shell.searchInput.cursorPosition = prefill.length;
                return;
            }
            // Ya abierto en el mismo monitor: si está en otro modo, quitar el prefijo para ir a modo apps
            if (root.activeMode !== "apps") {
                shell.searchInput.text = root._stripActiveModePrefix(shell.searchInput.text);
            }
            return;
        }

        var isHandover = shell.active && !shell.isClosing && !root._ownsShell;
        shell.requestOpen(root.ownerId, function(prevBodyH, prevExp) {
            root._sessionOpen = true;
            root._fadingOut = false;
            root._lockEpoch++;
            lockWatcher.running = false;
            lockCheck.running = false;
            if (AppService.focus_or_launch) {
                root._rebuildRunningAppWindows();
            }
            if (isHandover) {
                bodyFadeAnim.enabled = false;
                root._bodyOpacity = 0.0;
                bodyFadeAnim.enabled = Qt.binding(() => Theme.animationsEnabled && !GamemodeService.gamemodeActive);
                root._bodyOpacity = 1.0;
            } else {
                bodyFadeAnim.enabled = false;
                root._bodyOpacity = 1.0;
                bodyFadeAnim.enabled = Qt.binding(() => Theme.animationsEnabled && !GamemodeService.gamemodeActive);
            }
            // Aplicar prefill de forma síncrona y asegurar estado limpio de filtros
            if (typeof prefill === "string" && prefill !== "") {
                shell.searchInput.text = prefill;
                shell.searchInput.cursorPosition = prefill.length;
            } else {
                shell.resetSearchInput();
                root.activeMode = "apps";
                root.filterApps("");
            }
            lockCheck.epoch = root._lockEpoch;
            lockCheck.running = true;
        });
    }

    function hide() {
        if (shell && root._ownsShell) shell.closeShell();
    }

    function _doHide() {
        root._sessionOpen = false;
        root._fadingOut = false;
        root._lockEpoch++;
        lockWatcher.running = false;
        lockCheck.running = false;
        searchDebounceTimer.stop();
        root._pendingSearchText = "";
        calcDebounce.stop();
        fileRecursiveDebounce.stop();
        clipCooldownTimer.stop();
        root._fileListEpoch++;
        root._fileSearchEpoch++;
        if (qalcProc.running) qalcProc.running = false;
        if (fileListProc.running) fileListProc.running = false;
        if (fileSearchProc.running) fileSearchProc.running = false;
        if (clipListProc.running) clipListProc.running = false;
        if (clipPinDecoderProc.running) clipPinDecoderProc.running = false;
        if (clipTextPreviewDecoder.running) clipTextPreviewDecoder.running = false;
        if (clipPreviewDecoder.running) clipPreviewDecoder.running = false;
        calcQuery = "";
        calcResult = "";
        _activeAppQuery = "";
        _activeWindowQuery = "";
        _activeClipQuery = "";
        _activeFileHighlightQuery = "";
        _fileIsRecursive = false;
        fileHoveredIndex = -1;
        bodyFadeAnim.enabled = false;
        root._bodyOpacity = 1.0;
        bodyFadeAnim.enabled = Qt.binding(() => Theme.animationsEnabled && !GamemodeService.gamemodeActive);
        if (shell && root._ownsShell) {
            shell.loading = false;
            shell.resetSearchInput();
        }
        baseFiltered = [];
        filteredApps = [];
        filteredAppsChanged();
        selectedIndex = 0;
        selectedActionIndex = 0;
        activeMode = "apps";
        winAllItems = [];
        winFilteredItems = [];
        winSelectedIndex = 0;
        fileFilteredItems = [];
        fileSelectedIndex = 0;
        _fileListCacheDir = "";
        _fileListCacheEntries = [];
        emojiSelectedIndex = 0;
        emojiFilteredItems = [];
        bangMode = false;
        currentBangMatch = null;
        clipSelectedIndex = 0;
        clipHoveredIndex  = -1;
        _clipPreviewReady = false;
        _clipTextCache = ({});
        _clearPreviewState();
        if (root._clipPreviewDirty) {
            root._clipPreviewDirty = false;
            Quickshell.execDetached(["/bin/sh", "-c",
                'find "$0" -maxdepth 1 -type f -printf "%T@ %p\\0" 2>/dev/null | sort -rz -n | tail -z -n +16 | cut -z -d" " -f2- | xargs -0 -r rm -f --',
                root._clipPreviewDir]);
        }
        // Preservar clipRawHistItems y clipAllItems en memoria para apertura caliente e instantánea
        Quickshell.execDetached(["rm", "-f", lockFile]);
    }

    function toggle() {
        if (!shell) return;
        var focused = resolveFocusedScreen();
        if (shell.active && !shell.isClosing && root._ownsShell) {
            if (isDifferentMonitor(focused)) {
                migrateToMonitor(focused);
                return;
            }
            hide();
        } else {
            show("");
        }
    }

    function showClipboard(prefill) {
        if (!shell) return;
        var focused = resolveFocusedScreen();
        if (shell.active && !shell.isClosing && root._ownsShell) {
            if (isDifferentMonitor(focused)) {
                migrateToMonitor(focused);
            }
            if (!root.clipMode) {
                var stripped = root._stripActiveModePrefix(shell.searchInput.text);
                shell.searchInput.text = ":" + stripped;
                shell.searchInput.cursorPosition = shell.searchInput.text.length;
            } else {
                // Si ya está en clipMode, refrescar novedades de cliphist en background
                if (!clipListProc.running) clipListProc.running = true;
            }
            return;
        }
        var text = (typeof prefill === "string" && prefill !== "") ? ":" + prefill : ":";
        show(text);
    }

    // Calculadora: reconstruir filteredApps = baseFiltered + [calcItem?]
    function rebuildFiltered() {
        var res = baseFiltered.slice();
        if (AppService.enable_calculator && calcResult !== "") {
            var calcItem = {
                "name": I18n.t("launcher.calc.copy_result", "Copiar resultado: %1").replace("%1", calcResult),
                "calcValue": calcResult,
                "calcExpr": calcQuery,
                "isCalc": true,
                "command": [],
                "icon": "",
                "runInTerminal": false
            };
            if (AppService.calculator_position === "bottom") {
                res.push(calcItem);
            } else {
                res.unshift(calcItem);
            }
        }
        filteredApps = res;
        filteredAppsChanged();
    }

    // Filtrar apps
    function _normalizeCalcInput(q) {
        var s = String(q || "").trim();
        if (s === "") return "";
        s = s.replace(/^(\d+(?:[.,]\d+)?)\s*(?:%|percent)\s+(?:of|de)\s+(.+)$/i, "$1% * $2");
        s = s.replace(/^(\d+(?:[.,]\d+)?\s*[a-zA-Z°$€£¥]{1,6})\s+(?:in|en)\s+([a-zA-Z°$€£¥]{1,6})$/i, "$1 to $2");
        return s;
    }

    function filterApps(query) {
        calcResult = "";
        calcQuery = "";
        searchDebounceTimer.stop();
        root._pendingSearchText = "";
        calcDebounce.stop();
        if (qalcProc.running) qalcProc.running = false;
        if (resultsList) {
            resultsList.mouseNavActive = false;
        }
        if (query === "") {
            root._activeAppQuery = "";
            if (AppService.enable_frecency && AppService.show_recent_apps_on_empty) {
                baseFiltered = AppService.getRecentApps(AppService.recent_apps_count);
            } else {
                baseFiltered = [];
            }
            selectedIndex = 0;
            selectedActionIndex = 0;
            currentBangMatch = null;
            bangMode = false;
            rebuildFiltered();
            return;
        }

        // Detectar bang mode
        if (AppService.enable_bangs && query.startsWith("!")) {
            var bangMatches = AppService.matchBangsList(query);
            if (bangMatches.length > 0) {
                root._activeAppQuery = "";
                bangMode = true;
                currentBangMatch = bangMatches[0];
                var bangRows = [];
                for (var bi = 0; bi < bangMatches.length; bi++) {
                    var bm = bangMatches[bi];
                    var b = bm.bang;
                    var isCmd = (b.type || "url") === "command";
                    var iconPath = isCmd ? "" : AppService.bangIconPath(b.prefix);
                    var label = bm.partial
                        ? (b.prefix + "  —  " + b.name)
                        : (I18n.t("launcher.bang.open_in", "Abrir en") + " " + b.name + (bm.query !== "" ? ("  ·  " + bm.query) : ""));
                    bangRows.push({
                        "name": label,
                        "isBang": true,
                        "isBangPartial": Boolean(bm.partial),
                        "isBangCommand": isCmd,
                        "bangData": bm,
                        "command": [],
                        "icon": "",
                        "bangIconPath": iconPath,
                        "runInTerminal": false
                    });
                }
                baseFiltered = [];
                selectedIndex = 0;
                selectedActionIndex = 0;
                filteredApps = bangRows;
                filteredAppsChanged();
                return;
            }
        }
        currentBangMatch = null;
        bangMode = false;

        // Modo calculadora con prefijo "="
        if (AppService.enable_calculator && query.startsWith("=")) {
            root._activeAppQuery = "";
            var eqExpr = query.slice(1).trim();
            if (eqExpr === "") {
                baseFiltered = root._buildCalcHistoryRows();
                selectedIndex = 0;
                selectedActionIndex = 0;
                rebuildFiltered();
                return;
            }
            baseFiltered = [];
            selectedIndex = 0;
            selectedActionIndex = 0;
            rebuildFiltered();
            calcQuery = eqExpr;
            calcDebounce.restart();
            return;
        }

        // Si la query es exactamente un espacio simple (" "), ordenar todas las apps alfabéticamente
        if (query === " ") {
            root._activeAppQuery = "";
            var allSorted = AppService.apps.slice();
            allSorted.sort((a, b) => {
                var nameA = (a && a.name) ? String(a.name) : "";
                var nameB = (b && b.name) ? String(b.name) : "";
                var cmp = nameA.localeCompare(nameB, undefined, { sensitivity: "base", numeric: true });
                return cmp !== 0 ? cmp : nameA.localeCompare(nameB);
            });
            baseFiltered = allSorted;
        } else {
            root._activeAppQuery = query.trim();
            // Filtrado insensible a acentos y puntuación para apps
            var q = cleanText(query);
            if (q === "") {
                baseFiltered = AppService.apps.slice();
            } else {
                var tokens = q.split(/\s+/).filter(t => t.length > 0);
                var scoredResults = [];
                for (var i = 0; i < AppService.apps.length; i++) {
                    var app = AppService.apps[i];
                    var score = 0;
                    var idxEntry = (app && app.id && AppService.appSearchIndex) ? AppService.appSearchIndex[app.id] : null;
                    var appName, appComment, appExec, appGeneric, appKw;
                    if (idxEntry) {
                        appName = idxEntry._normName;
                        appComment = idxEntry._normComment;
                        appExec = idxEntry._normExec;
                        appGeneric = idxEntry._normGeneric;
                        appKw = idxEntry._normKeywords;
                    } else {
                        var meta = (app && app.id && AppService.appMeta) ? (AppService.appMeta[app.id] || {}) : {};
                        appName = cleanText(app.name || "");
                        appComment = cleanText(app.comment || "");
                        appExec = cleanText(app.exec || "");
                        appGeneric = cleanText(meta.generic || app.generic || "");
                        appKw = cleanText((meta.kw || []).join(" "));
                    }

                    var match = true;
                    for (var t = 0; t < tokens.length; t++) {
                        var token = tokens[t];
                        var nameIdx = appName.indexOf(token);
                        if (nameIdx !== -1) {
                            if (nameIdx === 0) score += 1000; // Coincidencia al inicio
                            else score += 500;                 // Subcadena
                        } else if (appGeneric.indexOf(token) !== -1) {
                            score += 300;
                        } else if (appKw.indexOf(token) !== -1) {
                            score += 200;
                        } else if (appComment.indexOf(token) !== -1) {
                            score += 100;
                        } else if (appExec.indexOf(token) !== -1) {
                            score += 50;
                        } else {
                            match = false;
                            break;
                        }
                    }
                    if (match) {
                        var frecBonus = (AppService.enable_frecency && app && app.id)
                            ? Math.min(400, Math.round(AppService.getFrecencyScore(app.id) * 25))
                            : 0;
                        scoredResults.push({ app: app, score: score + frecBonus });
                    }
                }

                // Ordenar por score descendente (las mejores coincidencias primero)
                scoredResults.sort((a, b) => b.score - a.score);
                baseFiltered = scoredResults.map(r => r.app);
            }
        }

        selectedIndex = 0;
        selectedActionIndex = 0;
        rebuildFiltered();

        // El cálculo matemático automático mantiene la query original para preservar operadores
        if (AppService.enable_calculator && AppService.calculator_trigger === "auto") {
            var rawQ = query.trim();
            if (looksLikeMath(rawQ)) {
                calcQuery = rawQ;
                calcDebounce.restart();
            }
        }
    }

    function looksLikeMath(q) {
        if (!q || typeof q !== "string") return false;
        var s = q.trim();
        if (s === "") return false;
        if (/\b(sqrt|sin|cos|tan|asin|acos|atan|log|ln|exp|abs|floor|ceil|round|pow|cbrt)\s*\(/i.test(s))
            return true;
        if (/^\s*\d+(?:[.,]\d+)?\s*(?:%|percent)\s+(?:of|de)\s+\d+/i.test(s))
            return true;
        if (/^\s*\d+(?:[.,]\d+)?\s*[a-zA-Z°$€£¥]{1,6}\s+(?:to|in|en)\s+[a-zA-Z°$€£¥]{1,6}\s*$/i.test(s))
            return true;
        if (!/\d/.test(s) || !/[+\-*\/^%()]/.test(s))
            return false;
        if (/^[~\/]/.test(s))
            return false;
        // Verificar que cualquier palabra alfabética sea constante/función matemática conocida o sufijo numérico (1e5 / 0xff)
        var stripped = s.replace(/\b0x[0-9a-f]+\b/gi, "0").replace(/\b\d+(?:\.\d+)?e[+-]?\d+\b/gi, "0");
        var words = stripped.match(/[a-zA-Z_]+/g);
        if (words) {
            var allowed = /^(pi|e|tau|phi|sqrt|sin|cos|tan|asin|acos|atan|log|ln|exp|abs|floor|ceil|round|pow|cbrt|mod|ans)$/i;
            for (var i = 0; i < words.length; i++) {
                if (!allowed.test(words[i])) return false;
            }
        }
        return true;
    }

    function launchCalcItem(item, copyWithExpr) {
        if (!item || !item.calcValue) return;
        if (item.calcExpr && item.calcValue) {
            root.recordCalcHistory(item.calcExpr, item.calcValue);
        }
        if (typeof DependencyService !== "undefined" && !DependencyService.require("wl-copy", "Clipboard")) {
            root.hide();
            return;
        }
        var payload = (copyWithExpr && item.calcExpr) ? (item.calcExpr + " = " + item.calcValue) : item.calcValue;
        Quickshell.execDetached(["wl-copy", "--", String(payload)]);
        root.hide();
    }

    function launchSelected(forceNewInstance) {
        if (filteredApps.length === 0)
            return;

        var idx = Math.max(0, Math.min(selectedIndex, filteredApps.length - 1));
        var app = filteredApps[idx];
        if (!app) return;
        if (app.isBang) {
            if (app.bangData && app.bangData.partial && shell) {
                var pfx = app.bangData.bang.prefix;
                shell.searchInput.text = pfx + " ";
                shell.searchInput.cursorPosition = shell.searchInput.text.length;
                return;
            }
            AppService.openBang(app.bangData.bang, app.bangData.query);
            root.hide();
            return;
        }
        if (app.isCalc) {
            root.launchCalcItem(app, forceNewInstance === true);
            return;
        }
        if (forceNewInstance !== true && AppService.focus_or_launch) {
            var rw = root.getRunningWindowForApp(app);
            if (rw && rw.address) {
                AppService.recordAppLaunch(app.id);
                Hyprland.dispatch('hl.dsp.focus({window="address:' + rw.address + '"})');
                root.hide();
                return;
            }
        }
        AppService.launch(app);
        root.hide();
    }

    // envDetect, xdgFilterProc, terminalDetect, launchProc → movidos a AppService

    Timer {
        id: calcDebounce

        interval: 300
        repeat: false
        onTriggered: {
            if (calcQuery !== "") {
                if (qalcProc.running) qalcProc.running = false;
                qalcProc.qInput = calcQuery;
                qalcProc.running = true;
            }
        }
    }

    Process {
        id: qalcProc

        property string qInput: ""

        command: ["/bin/sh", "-c", "exec qalc -t -- \"$1\"", "_", root._normalizeCalcInput(qInput)]
        running: false

        stdout: SplitParser {
            onRead: (line) => {
                if (!root._sessionOpen || root.activeMode !== "apps") return;
                if (qalcProc.qInput !== root.calcQuery) return;
                var r = line.trim();
                if (r !== "" && /[\d.]/.test(r) && !/error|undefined|warning/i.test(r)) {
                    calcResult = r;
                    rebuildFiltered();
                }
            }
        }
        onExited: (code, status) => {
            if (code === 127 || code === 126) {
                if (typeof DependencyService !== "undefined")
                    DependencyService.reportMissing("qalc", "Calculator");
            }
        }

    }

    // Lockfile Processes
    Process {
        id: lockCheck

        property int epoch: 0
        command: ["/bin/sh", "-c", 'mkdir -p -m 0700 "$(dirname "$0")" && touch "$0" && rm -f "$1" && echo new', lockFile, otherLockFile]
        running: false

        stdout: SplitParser {
            onRead: (line) => {
                if (line.trim() === "new" && root._sessionOpen && root.active && lockCheck.epoch === root._lockEpoch) {
                    lockWatcher.epoch = lockCheck.epoch;
                    lockWatcher.running = true;
                }
            }
        }

    }

    Process {
        id: lockWatcher
        property int epoch: 0
        command: ["/bin/sh", "-c", 'exec inotifywait -e delete_self "$0" 2>/dev/null', lockFile]
        running: false
        onExited: (code, status) => {
            if (code === 127 || code === 126) {
                if (typeof DependencyService !== "undefined")
                    DependencyService.reportMissing("inotifywait", "Launcher");
                return;
            }
            if (code !== 0) return;
            if (root._sessionOpen && root.active && !root._fadingOut && lockWatcher.epoch === root._lockEpoch) {
                root.hide();
            }
        }
    }

    // Procesos Clipboard
    Process {
        id: clipListProc
        command: ["cliphist", "list"]
        running: false

        property var _incomingBuffer: []

        onStarted: {
            _incomingBuffer = []
        }

        stdout: SplitParser {
            onRead: line => {
                if (!line) return
                if (clipListProc._incomingBuffer.length >= 200) return
                var tabIdx = line.indexOf("\t")
                if (tabIdx < 0) return
                var id = line.substring(0, tabIdx)
                var content = line.substring(tabIdx + 1)
                var isImage = false
                var ext = ""
                if (content.indexOf("[[ binary data ") === 0) {
                    var m = content.match(/png|jpeg|jpg|webp|gif/)
                    if (m) {
                        isImage = true
                        ext = m[0]
                    }
                }
                var isTruncated = !isImage && (content.length >= 95 || content.endsWith("…") || content.endsWith("..."))
                var displayStr = content.length > 240 ? (content.slice(0, 240) + "…") : content
                var clean = root.cleanText(content.length > 512 ? content.slice(0, 512) : content)
                var colorInfo = (AppService.clipboard_color_swatch && !isImage) ? MatchUtils.parseCssColor(content) : null
                clipListProc._incomingBuffer.push({
                    isPinned: false,
                    isImage: isImage,
                    clipId: id,
                    clipExt: ext,
                    imgPath: isImage ? (root._clipPreviewDir + "/" + id + "." + ext) : "",
                    display: displayStr,
                    meta: displayStr,
                    rawText: content,
                    isTruncated: isTruncated,
                    colorInfo: colorInfo,
                    cleanHay: clean,
                    value: line
                })

                // Fast-path arranque en frío: si la lista está completamente vacía,
                // pintar de inmediato las primeras 16 filas para respuesta visual instantánea.
                if (root.clipRawHistItems.length === 0 && clipListProc._incomingBuffer.length === 16) {
                    root.clipRawHistItems = clipListProc._incomingBuffer.slice()
                    root._rebuildClipboardMergedList(false)
                }
            }
        }
        onExited: (code, status) => {
            if (code === 127 || code === 126) {
                _incomingBuffer = []
                root._clipPendingRestart = false
                if (typeof DependencyService !== "undefined")
                    DependencyService.reportMissing("cliphist", "Launcher (Clipboard)")
                return
            }
            if (code !== 0) {
                _incomingBuffer = []
                if (root._clipPendingRestart) {
                    root._clipPendingRestart = false
                    running = true
                }
                return
            }
            root.clipRawHistItems = _incomingBuffer.slice()
            _incomingBuffer = []
            root._rebuildClipboardMergedList(false)

            if (root._clipPendingRestart) {
                root._clipPendingRestart = false
                running = true
            }
        }
    }

    Process {
        id: clipPreviewDecoder
        running: false

        function decode(clipId, path) {
            if (!clipId || !path) return
            root._clipPreviewDirty = true
            var cid = root._extractClipId(clipId)
            exec(["/bin/sh", "-c",
                'mkdir -p -m 0700 "$2" || exit 1; if [ -s "$1" ]; then printf "%s\\n" "$1"; exit 0; fi; cliphist decode "$0" > "$1"; if [ -s "$1" ]; then printf "%s\\n" "$1"; else rm -f "$1"; exit 1; fi',
                cid, path, root._clipPreviewDir])
        }

        stdout: SplitParser {
            onRead: line => {
                var finishedPath = line.trim()
                if (finishedPath !== "" && finishedPath === root.clipPreviewImagePath) {
                    root.activePreviewSource = "file://" + finishedPath
                }
            }
        }
        onExited: (code, status) => {
            if (code === 127 || code === 126) {
                if (typeof DependencyService !== "undefined")
                    DependencyService.reportMissing("cliphist", "Launcher (Clipboard)")
            }
        }
    }

    Process {
        id: clipTextPreviewDecoder
        property string targetClipId: ""
        property int reqSeq: 0
        running: false

        function decode(clipId, rawValue) {
            if (!clipId || !rawValue) return
            running = false
            targetClipId = clipId
            reqSeq = ++root._clipDecodeSeq
            var cid = root._extractClipId(clipId) || root._extractClipId(rawValue)
            exec(["cliphist", "decode", cid])
        }

        stdout: StdioCollector {
            onStreamFinished: {
                if (!root._sessionOpen || !root.clipMode || clipTextPreviewDecoder.reqSeq !== root._clipDecodeSeq) return
                var tid = clipTextPreviewDecoder.targetClipId
                if (!tid) return
                var raw = (text || "").replace(/\r\n/g, "\n")
                var truncated = raw.length > 4096
                var clipped = truncated ? raw.slice(0, 4096) : raw
                var lines = clipped === "" ? 0 : clipped.split("\n").length
                var chars = clipped.length
                var cacheCopy = Object.assign({}, root._clipTextCache || {})
                var keys = Object.keys(cacheCopy)
                if (keys.length >= 32) {
                    delete cacheCopy[keys[0]]
                }
                cacheCopy[tid] = {
                    fullText: truncated ? "" : raw,
                    previewText: clipped,
                    lineCount: lines,
                    charCount: chars,
                    truncated: truncated
                }
                root._clipTextCache = cacheCopy
                if (root._activeClipPreviewItem && root._activeClipPreviewItem.clipId === tid) {
                    root._updateClipPreview()
                }
            }
        }
        onExited: (code, status) => {
            if (code === 127 || code === 126) {
                if (typeof DependencyService !== "undefined")
                    DependencyService.reportMissing("cliphist", "Launcher (Clipboard)")
            }
        }
    }

    Process {
        id: clipPinDecoderProc
        running: false

        function decodeAndPin(rawValue) {
            if (!rawValue) return
            var cid = root._extractClipId(rawValue)
            exec(["cliphist", "decode", cid])
        }

        stdout: StdioCollector {
            onStreamFinished: {
                var full = text || ""
                if (full.trim() !== "") {
                    AppService.toggleClipboardPin(full)
                }
            }
        }
        onExited: (code, status) => {
            if (code === 127 || code === 126) {
                if (typeof DependencyService !== "undefined")
                    DependencyService.reportMissing("cliphist", "Launcher (Clipboard)")
            }
        }
    }


    readonly property int _maxVisible: Math.max(4, Math.min(10, AppService.max_visible_results))
    readonly property int _itemH: 48
    readonly property int _twoLineH: 54
    readonly property int _emojiCatBarH: 42
    readonly property var _activeModel: {
        switch (root.activeMode) {
            case "clipboard": return root.clipFilteredItems;
            case "emoji":     return root.emojiFilteredItems;
            case "windows":   return root.winFilteredItems;
            case "files":     return root.fileFilteredItems;
            default:          return root.filteredApps;
        }
    }
    readonly property int _activeCurrentIndex: {
        switch (root.activeMode) {
            case "clipboard": return root.clipSelectedIndex;
            case "emoji":     return root.emojiSelectedIndex;
            case "windows":   return root.winSelectedIndex;
            case "files":     return root.fileSelectedIndex;
            default:          return root.selectedIndex;
        }
    }
    readonly property int _activeLen: root._activeModel ? root._activeModel.length : 0
    readonly property int _activeRowH: (root.activeMode === "windows" || (root.activeMode === "files" && root._fileIsRecursive))
        ? root._twoLineH
        : (root.clipMode ? root.clipRowH : root._itemH)
    readonly property string _searchTrimmed: (root.shell && root.shell.searchInput) ? root.shell.searchInput.text.trim() : ""
    readonly property bool settledEmptyState: {
        if (!root.shell || !root._sessionOpen) return false;
        if (root._activeLen > 0) return false;
        if (root.emojiMode) return true;
        if (root.activeMode === "clipboard") return root._searchTrimmed !== "" && !clipListProc.running && !searchDebounceTimer.running;
        if (root.activeMode === "windows") return root._searchTrimmed !== "" && !searchDebounceTimer.running;
        if (root.activeMode === "files") return root._searchTrimmed !== "" && !root.shell.loading && !fileListProc.running && !fileSearchProc.running && !fileRecursiveDebounce.running && !searchDebounceTimer.running;
        return root._searchTrimmed !== "" && !searchDebounceTimer.running && !calcDebounce.running && !qalcProc.running;
    }
    property bool emptyStateSticky: false
    readonly property int activeResultCount: root._activeLen
    readonly property string searchTrimmedLive: root._searchTrimmed
    readonly property bool sessionOpenState: root._sessionOpen

    onSettledEmptyStateChanged: {
        if (settledEmptyState) emptyStateSticky = true;
    }
    onActiveResultCountChanged: {
        if (activeResultCount > 0) emptyStateSticky = false;
    }
    onSearchTrimmedLiveChanged: {
        if (searchTrimmedLive === "" && !emojiMode) emptyStateSticky = false;
    }
    onSessionOpenStateChanged: {
        if (!sessionOpenState) emptyStateSticky = false;
    }

    readonly property bool _showEmptyState: {
        if (!root.shell || !root._sessionOpen) return false;
        if (root._activeLen > 0) return false;
        if (root.emojiMode) return true;
        if (root._searchTrimmed === "") return false;
        return root.settledEmptyState || root.emptyStateSticky;
    }
    readonly property int _resultsH: {
        if (emojiMode) {
            var count = Math.min(Math.max(_activeLen, 1), _maxVisible)
            return _emojiCatBarH + count * _activeRowH + 16
        }
        if (_activeLen > 0) {
            return Math.min(_activeLen, _maxVisible) * _activeRowH + (root.clipMode && _clipConf.showShortcutHint ? 38 : 16)
        }
        if (_showEmptyState) {
            return 64
        }
        return 0
    }
    readonly property int _firstVisibleIdx: (resultsList && resultsList.count > 0)
        ? Math.max(0, Math.min(resultsList.count - 1, Math.floor((resultsList.targetContentY + 2) / Math.max(1, root._activeRowH))))
        : 0

    function _activeSelectedIndex() {
        return root._activeCurrentIndex;
    }

    function _setActiveSelectedIndex(idx) {
        switch (root.activeMode) {
            case "clipboard": root.clipSelectedIndex = idx; break;
            case "emoji":     root.emojiSelectedIndex = idx; root.selectedActionIndex = 0; break;
            case "windows":   root.winSelectedIndex = idx; break;
            case "files":     root.fileSelectedIndex = idx; break;
            default:          root.selectedIndex = idx; root.selectedActionIndex = 0; break;
        }
    }

    function _showAltBadge(slotOffset) {
        return AppService.enable_alt_number_shortcuts
            && AppService.show_alt_number_badges
            && Boolean(root.shell && root.shell.altHeld)
            && slotOffset >= 0
            && slotOffset < root._maxVisible;
    }

    function _activateCurrent(shiftHeld) {
        if (root.activeMode === "emoji") {
            root.emojiLaunchSelected();
        } else if (root.activeMode === "clipboard") {
            root.clipLaunchSelected(shiftHeld);
        } else if (root.activeMode === "windows") {
            root.winFocusSelected();
        } else if (root.activeMode === "files") {
            root.fileOpenSelected(shiftHeld);
        } else {
            if (!shiftHeld && root.selectedActionIndex > 0 && root.filteredApps.length > 0) {
                var safeIdx = Math.max(0, Math.min(root.selectedIndex, root.filteredApps.length - 1));
                var app = root.filteredApps[safeIdx];
                var actions = root.getRowActions(app);
                var actIdx = root.selectedActionIndex - 1;
                if (actIdx >= 0 && actIdx < actions.length) {
                    root.executeRowAction(actions[actIdx]);
                    return;
                }
            }
            root.launchSelected(shiftHeld);
        }
    }

    // Bindings hacia la ventana compartida (activos sólo cuando "app" posee el shell)
    Binding { target: root.shell; property: "pillWidth"; value: 560; when: root._ownsShell }
    Binding { target: root.shell; property: "pillHeight"; value: 56; when: root._ownsShell }
    Binding { target: root.shell; property: "pillAnchor"; value: "center"; when: root._ownsShell }
    Binding { target: root.shell; property: "marginTop"; value: 80; when: root._ownsShell }
    Binding { target: root.shell; property: "marginBottom"; value: 80; when: root._ownsShell }
    Binding { target: root.shell; property: "bodyHeight"; value: root._resultsH; when: root._ownsShell }
    Binding { target: root.shell; property: "expanded"; value: root._activeLen > 0 || root.emojiMode || root._showEmptyState; when: root._ownsShell }
    Binding { target: root.shell; property: "bgOpacity"; value: AppService.effectiveBgOpacity; when: root._ownsShell }
    Binding { target: root.shell; property: "compactRadius"; value: AppService.effectiveCompactRadius; when: root._ownsShell }
    Binding { target: root.shell; property: "expandedRadius"; value: AppService.effectiveExpandedRadius; when: root._ownsShell }
    Binding { target: root.shell; property: "adaptiveHighlightContrast"; value: AppService.adaptive_highlight_contrast; when: root._ownsShell }
    Binding { target: root.shell; property: "highContrastHighlight"; value: AppService.high_contrast_highlight; when: root._ownsShell }
    Binding { target: root.shell; property: "backdropTriggerKey"; value: (root.shell ? root.shell.searchInput.text : "") + "|" + Math.round(root.shell ? root.shell.cardHeight : 0); when: root._ownsShell }
    Binding {
        target: root.shell
        property: "iconSource"
        value: Theme.iconsPath + (
            root.emojiMode ? "smile.svg" :
            (root.clipMode ? "clipboard.svg" :
            (root.activeMode === "windows" ? "tab.svg" :
            (root.activeMode === "files" ? "folder.svg" :
            (root.bangMode ? "travel-explore.svg" :
            ((root.shell && root.shell.searchInput.text.startsWith("=") && AppService.enable_calculator) ? "calculate.svg" : "search.svg")))))
        )
        when: root._ownsShell
    }
    Binding {
        target: root.shell
        property: "iconColor"
        value: (root.activeMode !== "apps") ? Theme.accent : (root.bangMode ? Theme.color2 : Theme.text)
        when: root._ownsShell
    }
    Binding {
        target: root.shell
        property: "iconOpacity"
        value: (root.activeMode !== "apps" || root.bangMode) ? 1.0 : 0.5
        when: root._ownsShell
    }
    Binding { target: root.shell; property: "iconMipmap"; value: false; when: root._ownsShell }
    Binding {
        target: root.shell
        property: "showPlaceholder"
        value: {
            if (!root.shell) return true;
            var txt = root.shell.searchInput.text;
            if (root.emojiMode) return txt === ";";
            if (root.clipMode) return txt === ":";
            if (root.activeMode === "windows") return txt === "@" || txt === "w:";
            if (root.activeMode === "files") return false;
            return txt.length === 0;
        }
        when: root._ownsShell
    }
    Binding {
        target: root.shell
        property: "placeholderText"
        value: {
            if (root.emojiMode) return I18n.t("emoji.search_placeholder", "Buscar…");
            if (root.clipMode) return I18n.t("launcher.clip_placeholder", "Seleccioná para copiar…");
            if (root.activeMode === "windows") return I18n.t("launcher.windows.placeholder", "Buscar ventana abierta…");
            if (root.activeMode === "files") return I18n.t("launcher.files.placeholder", "Buscar archivos (~ o /)…");
            return _deCount > 0
                ? I18n.t("launcher.search_placeholder") + " (" + _deCount + " " + I18n.t("launcher.apps", "apps") + ")"
                : I18n.t("launcher.search_placeholder");
        }
        when: root._ownsShell
    }
    Binding { target: root.shell; property: "passwordMode"; value: false; when: root._ownsShell }
    Binding { target: root.shell; property: "sendActive"; value: root._activeLen > 0; when: root._ownsShell }
    Binding { target: root.shell; property: "resultsListItem"; value: resultsList; when: root._ownsShell }

    Connections {
        target: root.shell
        function onClosed() {
            if (root._sessionOpen || root._ownsShell || root._fadingOut || root.activeMode !== "apps" || root.filteredApps.length > 0 || root.winFilteredItems.length > 0 || root.fileFilteredItems.length > 0) {
                root._doHide();
            }
        }
        function onHandoverFadeOut(outgoingOwnerId) {
            if (outgoingOwnerId === root.ownerId) {
                root._fadingOut = true;
                bodyFadeAnim.enabled = true;
                root._bodyOpacity = 0.0;
            }
        }
        function onHandoverAborted(ownerId) {
            if (ownerId === root.ownerId) {
                root._fadingOut = false;
                bodyFadeAnim.enabled = true;
                root._bodyOpacity = 1.0;
            }
        }
        function onHandoverCleanup(outgoingOwnerId) {
            if (outgoingOwnerId === root.ownerId) {
                root._doHide();
            }
        }
    }

    property string _pendingSearchText: ""

    Timer {
        id: searchDebounceTimer
        interval: 45
        repeat: false
        onTriggered: root._applySearchText(root._pendingSearchText)
    }

    function _applySearchText(text) {
        var mode = root.detectModeForText(text);
        if (mode === "emoji") {
            root.emojiFilterItems(text.slice(1));
        } else if (mode === "clipboard") {
            root.clipFilterItems(text.slice(1), false);
        } else if (mode === "windows") {
            root.winFilterItems(root._windowQueryFromText(text), false);
        } else if (mode === "files") {
            root.fileSearchQuery(text);
        } else {
            root.filterApps(text);
        }
    }

    function _flushSearchDebounce() {
        if (searchDebounceTimer.running) {
            searchDebounceTimer.stop()
            root._applySearchText(root._pendingSearchText)
        }
    }

    Connections {
        target: root.shell
        enabled: root._ownsShell

        function onEscapePressed() { root.hide(); }
        function onBackPressed() {
            if (root.activeMode === "files") {
                root.fileNavigateParent();
            }
        }
        function onSendClicked() {
            root._flushSearchDebounce()
            root._activateCurrent(false)
        }

        function onSearchTextChanged(text) {
            root._pendingSearchText = text
            var nextMode = root.detectModeForText(text)
            if (nextMode !== "apps") {
                root.bangMode = false
                root.currentBangMatch = null
                calcDebounce.stop()
                root.calcQuery = ""
                root.calcResult = ""
            }
            root.activeMode = nextMode

            if (nextMode === "emoji") {
                if (text === ";") {
                    searchDebounceTimer.stop()
                    root.emojiFilterItems("")
                } else {
                    searchDebounceTimer.restart()
                }
            } else if (nextMode === "clipboard") {
                if (text === ":") {
                    searchDebounceTimer.stop()
                    root.clipFilterItems("", false)
                } else {
                    searchDebounceTimer.restart()
                }
            } else if (nextMode === "windows") {
                if (text === "@" || text === "w:") {
                    searchDebounceTimer.stop()
                    root.winFilterItems("", false)
                } else {
                    searchDebounceTimer.restart()
                }
            } else if (nextMode === "files") {
                if (text === "~" || text === "~/" || text === "/" || text.endsWith("/")) {
                    searchDebounceTimer.stop()
                    root.fileSearchQuery(text)
                } else {
                    searchDebounceTimer.restart()
                }
            } else {
                if (text === "") {
                    searchDebounceTimer.stop()
                    root.filterApps("")
                } else {
                    searchDebounceTimer.restart()
                }
            }
        }

        function onReturnPressed() {
            root._flushSearchDebounce()
            root._activateCurrent(false)
        }

        function onShiftReturnPressed() {
            root._flushSearchDebounce()
            root._activateCurrent(true)
        }

        function onAltNumberPressed(slot) {
            if (!AppService.enable_alt_number_shortcuts) return
            if (slot < 0 || slot >= root._maxVisible) return
            root._flushSearchDebounce()
            var targetIdx = resultsList.firstVisibleIndex() + slot
            if (targetIdx >= 0 && targetIdx < root._activeLen) {
                root._setActiveSelectedIndex(targetIdx)
                root.selectedActionIndex = 0
                root._activateCurrent(false)
            }
        }

        function onUpPressed() {
            resultsList.registerNavKey()
            root.clipHoveredIndex = -1
            root.fileHoveredIndex = -1
            var len = root._activeLen
            if (len > 0) {
                var idx = root._activeSelectedIndex()
                root._setActiveSelectedIndex(idx <= 0 ? len - 1 : idx - 1)
            }
        }

        function onDownPressed() {
            resultsList.registerNavKey()
            root.clipHoveredIndex = -1
            root.fileHoveredIndex = -1
            var len = root._activeLen
            if (len > 0) {
                var idx = root._activeSelectedIndex()
                root._setActiveSelectedIndex(idx >= len - 1 ? 0 : idx + 1)
            }
        }

        function onPageUpPressed() {
            resultsList.registerNavKey()
            root.clipHoveredIndex = -1
            root.fileHoveredIndex = -1
            if (root._activeLen > 0) {
                var step = Math.max(1, root._maxVisible - 1)
                var idx = root._activeSelectedIndex()
                root._setActiveSelectedIndex(Math.max(0, idx - step))
            }
        }

        function onPageDownPressed() {
            resultsList.registerNavKey()
            root.clipHoveredIndex = -1
            root.fileHoveredIndex = -1
            if (root._activeLen > 0) {
                var step = Math.max(1, root._maxVisible - 1)
                var idx = root._activeSelectedIndex()
                root._setActiveSelectedIndex(Math.min(root._activeLen - 1, idx + step))
            }
        }

        function onHomePressed() {
            resultsList.registerNavKey()
            root.clipHoveredIndex = -1
            root.fileHoveredIndex = -1
            if (root._activeLen > 0) {
                root._setActiveSelectedIndex(0)
            }
        }

        function onEndPressed() {
            resultsList.registerNavKey()
            root.clipHoveredIndex = -1
            root.fileHoveredIndex = -1
            if (root._activeLen > 0) {
                root._setActiveSelectedIndex(root._activeLen - 1)
            }
        }

        function onTabPressed(event) {
            if (root.emojiMode && emojiDataLoader.item && emojiDataLoader.item.categories && emojiDataLoader.item.categories.length > 0) {
                root.emojiActiveCategory = (root.emojiActiveCategory + 1) % emojiDataLoader.item.categories.length
                root.selectedActionIndex = 0
                shell.searchInput.text = ";"
                root.emojiFilterItems("")
                event.accepted = true
                return
            }
            if (root.clipMode) {
                root.clipTogglePinSelected()
                event.accepted = true
                return
            }
            if (root.activeMode === "files") {
                root.fileAutocompleteSelected()
                event.accepted = true
                return
            }
            if (root.activeMode === "apps" && root.filteredApps.length > 0) {
                var idx = Math.max(0, Math.min(root.selectedIndex, root.filteredApps.length - 1))
                var item = root.filteredApps[idx]
                if (item && item.isBang && item.isBangPartial && item.bangData && item.bangData.bang) {
                    shell.searchInput.text = item.bangData.bang.prefix + " "
                    shell.searchInput.cursorPosition = shell.searchInput.text.length
                    event.accepted = true
                    return
                }
            }
        }

        function onBacktabPressed(event) {
            if (root.emojiMode && emojiDataLoader.item && emojiDataLoader.item.categories && emojiDataLoader.item.categories.length > 0) {
                root.emojiActiveCategory = (root.emojiActiveCategory - 1 + emojiDataLoader.item.categories.length) % emojiDataLoader.item.categories.length
                root.selectedActionIndex = 0
                shell.searchInput.text = ";"
                root.emojiFilterItems("")
                event.accepted = true
                return
            }
            if (root.activeMode === "files") {
                root.fileNavigateParent()
                event.accepted = true
                return
            }
        }

        function onLeftPressed(event) {
            if (root.emojiMode) {
                var currentItem = (root.emojiFilteredItems && root.emojiSelectedIndex >= 0 && root.emojiSelectedIndex < root.emojiFilteredItems.length) ? root.emojiFilteredItems[root.emojiSelectedIndex] : null
                if (currentItem && currentItem.supportsSkinTone) {
                    root.selectedActionIndex = root.selectedActionIndex <= 0 ? 5 : root.selectedActionIndex - 1
                    event.accepted = true
                    return
                }
            } else if (root.activeMode === "apps" && root.filteredApps.length > 0) {
                var safeL = Math.max(0, Math.min(root.selectedIndex, root.filteredApps.length - 1))
                var app = root.filteredApps[safeL]
                var actCount = root.getRowActions(app).length
                if (actCount > 0) {
                    root.selectedActionIndex = root.selectedActionIndex <= 0 ? actCount : root.selectedActionIndex - 1
                    event.accepted = true
                    return
                }
            }
        }

        function onRightPressed(event) {
            if (root.emojiMode) {
                var currentItem = (root.emojiFilteredItems && root.emojiSelectedIndex >= 0 && root.emojiSelectedIndex < root.emojiFilteredItems.length) ? root.emojiFilteredItems[root.emojiSelectedIndex] : null
                if (currentItem && currentItem.supportsSkinTone) {
                    root.selectedActionIndex = root.selectedActionIndex >= 5 ? 0 : root.selectedActionIndex + 1
                    event.accepted = true
                    return
                }
            } else if (root.activeMode === "apps" && root.filteredApps.length > 0) {
                var safeR = Math.max(0, Math.min(root.selectedIndex, root.filteredApps.length - 1))
                var app = root.filteredApps[safeR]
                var actCount = root.getRowActions(app).length
                if (actCount > 0) {
                    root.selectedActionIndex = root.selectedActionIndex >= actCount ? 0 : root.selectedActionIndex + 1
                    event.accepted = true
                    return
                }
            }
        }

        function onKeyPressed(event) {
            if (root.activeMode === "files" && event.key === Qt.Key_Backspace
                    && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.ShiftModifier | Qt.MetaModifier))) {
                if (root._handleFileBackspace()) {
                    event.accepted = true;
                    return;
                }
            }
            var hasCtrl = Boolean(event.modifiers & Qt.ControlModifier);
            if (hasCtrl && event.key === Qt.Key_1) {
                if (root.clipMode) { root.clipDeleteSelected(); event.accepted = true; }
                else if (root.activeMode === "windows") { root.winCloseSelected(); event.accepted = true; }
                else if (root.activeMode === "files") { root.fileCopyPathSelected(); event.accepted = true; }
            } else if (hasCtrl && event.key === Qt.Key_2) {
                if (root.clipMode) { root.clipWipeAll(); event.accepted = true; }
                else if (root.activeMode === "windows") { root.winMoveToCurrentWsSelected(); event.accepted = true; }
            } else if (hasCtrl && event.key === Qt.Key_P) {
                if (root.clipMode) { root.clipTogglePinSelected(); event.accepted = true; }
            }
        }
    }

    Item {
        id: appBody
        parent: root.shell ? root.shell.bodyParent : null
        anchors.fill: parent
        visible: (root._ownsShell || root._fadingOut) && opacity > 0.001
        opacity: root._bodyOpacity

        Shortcut {
            sequence: "Ctrl+P"
            enabled: root._ownsShell && root._windowVisible && root.clipMode
            context: Qt.WindowShortcut
            onActivated: root.clipTogglePinSelected()
        }

        // Barra de categorías de emojis
        Item {
            id: emojiCategoryBar
            visible: root.emojiMode
            height: visible ? 42 : 0
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                leftMargin: 16
                rightMargin: 16
            }

            Rectangle {
                id: catPill
                readonly property int catCount: (emojiDataLoader.item && emojiDataLoader.item.categories) ? emojiDataLoader.item.categories.length : 9
                readonly property real btnWidth: catCount > 0 ? Math.floor((catRow.width - catRow.spacing * (catCount - 1)) / catCount) : 0
                y: 4
                x: root.emojiActiveCategory * (btnWidth + catRow.spacing)
                width: btnWidth
                height: 34
                radius: 8
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)

                Behavior on x {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    SpringAnimation {
                        spring: 10.8
                        damping: 0.70
                        mass: 0.90
                        epsilon: 0.85
                    }
                }
            }

            Row {
                id: catRow
                anchors.fill: parent
                spacing: 3

                Repeater {
                    model: (emojiDataLoader.item && emojiDataLoader.item.categories) ? emojiDataLoader.item.categories : []

                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        readonly property bool isActive: root.emojiActiveCategory === index

                        width: catPill.btnWidth
                        height: 34
                        anchors.verticalCenter: parent.verticalCenter
                        radius: 8
                        color: (!isActive && catHov.hovered)
                            ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                            : "transparent"

                        Behavior on color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 120 }
                        }

                        HoverHandler { id: catHov }

                        Rectangle {
                            visible: isActive
                            anchors {
                                bottom: parent.bottom
                                horizontalCenter: parent.horizontalCenter
                                bottomMargin: 3
                            }
                            width: 14
                            height: 2
                            radius: 1
                            color: Theme.accent
                        }

                        Image {
                            anchors.centerIn: parent
                            width: 18
                            height: 18
                            source: Theme.iconsPath + modelData.icon
                            sourceSize: Qt.size(18, 18)
                            layer.enabled: root._windowVisible
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: isActive ? Theme.accent : Theme.muted
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.emojiActiveCategory = index
                                root.selectedActionIndex = 0
                                shell.searchInput.text = ";"
                                root.emojiFilterItems("")
                                shell.focusInput()
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            visible: root.emojiMode ? AppService.show_separator : ((root._activeLen > 0 || root._showEmptyState) && AppService.show_separator)
            opacity: (root.emojiMode ? AppService.show_separator : ((root._activeLen > 0 || root._showEmptyState) && AppService.show_separator)) ? 1 : 0
            height: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
            anchors {
                top: root.emojiMode ? emojiCategoryBar.bottom : parent.top
                left: parent.left; leftMargin: 16
                right: parent.right; rightMargin: 16
            }
            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 150 }
            }
        }

        Text {
            id: clipHintBar
            visible: root.clipMode && _clipConf.showShortcutHint && root._activeLen > 0
            anchors { top: parent.top; left: parent.left; leftMargin: 20; right: parent.right; rightMargin: 20 }
            height: visible ? 22 : 0
            verticalAlignment: Text.AlignVCenter
            text: "Enter: " + (AppService.clipboard_direct_paste
                    ? I18n.t("launcher.clipboard.hint_paste", "Pegar")
                    : I18n.t("launcher.clipboard.hint_copy", "Copiar"))
                + "  ·  Tab / Ctrl+P: " + I18n.t("launcher.clipboard.hint_pin", "Fijar")
                + "  ·  Ctrl+1: " + I18n.t("launcher.clipboard.hint_delete", "Borrar")
                + "  ·  Ctrl+2: " + I18n.t("launcher.clipboard.hint_wipe", "Limpiar")
            color: Theme.muted
            font { pixelSize: Theme.fontSizeBody; family: Theme.fontFamily }
            elide: Text.ElideRight
        }

        Item {
            id: resultsContainer
            visible: root._activeLen > 0 || root.emojiMode || root._showEmptyState
            clip: true
            anchors {
                top: root.emojiMode ? emojiCategoryBar.bottom : ((root.clipMode && _clipConf.showShortcutHint && root._activeLen > 0) ? clipHintBar.bottom : parent.top)
                topMargin: root.emojiMode ? 6 : 8
                left: parent.left; leftMargin: 8
                right: parent.right; rightMargin: 8
                bottom: parent.bottom
                bottomMargin: 8
            }

            Row {
                anchors.centerIn: parent
                spacing: 8
                visible: root._showEmptyState

                Image {
                    id: emptyStateIcon
                    visible: !root.emojiMode
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16; height: 16
                    source: Theme.iconsPath + (
                        root.activeMode === "windows" ? "tab.svg" :
                        (root.activeMode === "files" ? "folder.svg" :
                        (root.activeMode === "clipboard" ? "clipboard.svg" :
                        (root._searchTrimmed === "=" && AppService.enable_calculator ? "calculate.svg" : "search.svg")))
                    )
                    sourceSize: Qt.size(16, 16)
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    layer.enabled: root._windowVisible && root._showEmptyState && !root.emojiMode
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: Theme.muted
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, Math.max(40, resultsContainer.width - (emptyStateIcon.visible ? 40 : 16)))
                    elide: Text.ElideRight
                    text: {
                        if (root.emojiMode) {
                            return (root.emojiActiveCategory === 0 && shell && shell.searchInput.text.trim() === ";")
                                ? I18n.t("emoji.empty.no_recents", "No hay emojis recientes")
                                : I18n.t("emoji.empty.no_results", "Sin resultados").replace("%1", shell ? shell.searchInput.text.slice(1).trim() : "");
                        }
                        if (root.activeMode === "windows") {
                            var winQ = root._windowQueryFromText(root._searchTrimmed).trim();
                            return winQ === ""
                                ? I18n.t("launcher.windows.empty", "No hay ventanas abiertas")
                                : I18n.t("launcher.common.no_results", "Sin resultados para «%1»").replace("%1", winQ);
                        }
                        if (root.activeMode === "files") {
                            return I18n.t("launcher.files.empty", "No se encontraron archivos");
                        }
                        if (root.activeMode === "clipboard") {
                            var clipQ = root._searchTrimmed.slice(1).trim();
                            return clipQ !== ""
                                ? I18n.t("launcher.common.no_results", "Sin resultados para «%1»").replace("%1", clipQ)
                                : I18n.t("launcher.common.no_results", "Sin resultados para «%1»").replace("%1", I18n.t("launcher.clip_placeholder", "Portapapeles"));
                        }
                        if (root._searchTrimmed === "=" && AppService.enable_calculator) {
                            return I18n.t("launcher.calc.placeholder", "Escribí una expresión matemática…");
                        }
                        return I18n.t("launcher.common.no_results", "Sin resultados para «%1»").replace("%1", root._searchTrimmed);
                    }
                    color: Theme.muted
                    font { pixelSize: Theme.fontSizeTitle; family: Theme.fontFamily }
                }
            }

            LauncherHighlight {
                id: hlRect
                listView: resultsList
                containerHeight: resultsContainer.height
                scrollbarReservedSpace: resultsList.reservedSpace
                itemTop: curIdx >= 0 ? curIdx * root._activeRowH : 0
                itemHeight: root._activeRowH
                defaultRowHeight: root._activeRowH
                baseRadius: AppService.effectiveHighlightRadius
                expandedRadius: AppService.effectiveExpandedRadius
                showIndicator: AppService.show_highlight_indicator
                cardAnimating: Boolean(shell && shell.cardHeightAnimating)
                highContrastMode: root.effectiveHighContrast
            }

            LauncherResultsList {
                id: resultsList
                anchors.fill: parent
                model: root._activeModel
                currentIndex: root._activeCurrentIndex
                defaultRowHeight: root._activeRowH
                scrollbarSuppressed: !(shell && shell.scrollbarReady)

                onItemHovered: function(idx) {
                    if (root.emojiMode) {
                        if (root.emojiSelectedIndex !== idx) {
                            root.emojiSelectedIndex = idx
                            root.selectedActionIndex = 0
                        }
                    } else if (root.clipMode) {
                        root.clipSelectedIndex = idx
                        root.clipHoveredIndex = idx
                    } else if (root.activeMode === "windows") {
                        root.winSelectedIndex = idx
                    } else if (root.activeMode === "files") {
                        root.fileSelectedIndex = idx
                        root.fileHoveredIndex = idx
                    } else {
                        root.selectedIndex = idx
                        root.selectedActionIndex = 0
                    }
                }

                onWheelSelectIndex: function(idx) {
                    if (root.emojiMode) {
                        root.emojiSelectedIndex = idx
                        root.selectedActionIndex = 0
                    } else if (root.clipMode) {
                        root.clipSelectedIndex = idx
                        root.clipHoveredIndex = idx
                    } else if (root.activeMode === "windows") {
                        root.winSelectedIndex = idx
                    } else if (root.activeMode === "files") {
                        root.fileSelectedIndex = idx
                        root.fileHoveredIndex = idx
                    } else {
                        root.selectedIndex = idx
                        root.selectedActionIndex = 0
                    }
                }

                onHorizontalWheel: function(deltaX) {
                    if (root.emojiMode) {
                        var currentItem = (root.emojiFilteredItems && root.emojiSelectedIndex >= 0 && root.emojiSelectedIndex < root.emojiFilteredItems.length) ? root.emojiFilteredItems[root.emojiSelectedIndex] : null
                        if (currentItem && currentItem.supportsSkinTone) {
                            if (deltaX < 0) {
                                root.selectedActionIndex = root.selectedActionIndex >= 5 ? 0 : root.selectedActionIndex + 1
                            } else {
                                root.selectedActionIndex = root.selectedActionIndex <= 0 ? 5 : root.selectedActionIndex - 1
                            }
                        }
                    } else if (root.activeMode === "apps" && root.filteredApps.length > 0) {
                        var safeW = Math.max(0, Math.min(root.selectedIndex, root.filteredApps.length - 1))
                        var app = root.filteredApps[safeW]
                        var actCount = root.getRowActions(app).length
                        if (actCount > 0) {
                            if (deltaX < 0) {
                                root.selectedActionIndex = root.selectedActionIndex >= actCount ? 0 : root.selectedActionIndex + 1
                            } else {
                                root.selectedActionIndex = root.selectedActionIndex <= 0 ? actCount : root.selectedActionIndex - 1
                            }
                        }
                    }
                }

            delegate: Rectangle {
                id: rowDelegate
                required property var modelData
                required property int index
                readonly property int rowIndex: index
                readonly property int slotOffset: index - root._firstVisibleIdx
                readonly property bool isSel: index === root._activeCurrentIndex
                readonly property bool isLastItem: index === resultsList.count - 1
                readonly property var runningWin: {
                    var _rv = root._runningWindowsVersion
                    if (root.activeMode !== "apps" || !AppService.focus_or_launch || !modelData || !modelData.id || modelData.isCalc || modelData.isBang || modelData.isEmoji || modelData.isWindow || modelData.isFile)
                        return null
                    return root.getRunningWindowForApp(modelData)
                }
                readonly property var rowActions: (root.activeMode === "apps" && modelData) ? root.getRowActions(modelData) : []
                readonly property color hlAccentHexColor: isSel ? root.selectionFgColor(Theme.accent) : Theme.accent
                readonly property string hlAccentHex: hlAccentHexColor.toString()

                width: resultsList.width - resultsList.reservedSpace
                height: root._activeRowH
                topLeftRadius: AppService.effectiveHighlightRadius
                topRightRadius: AppService.effectiveHighlightRadius
                bottomLeftRadius: (isLastItem && AppService.effectiveHighlightRadius < AppService.effectiveExpandedRadius)
                    ? AppService.effectiveExpandedRadius
                    : AppService.effectiveHighlightRadius
                bottomRightRadius: (isLastItem && AppService.effectiveHighlightRadius < AppService.effectiveExpandedRadius)
                    ? AppService.effectiveExpandedRadius
                    : AppService.effectiveHighlightRadius
                color: (!isSel && resultsList.mouseNavActive && rowHov.containsMouse) ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07) : "transparent"
                Behavior on color {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    ColorAnimation { duration: 100 }
                }
                HoverHandler {
                    id: rowHov
                    onHoveredChanged: {
                        if (root.clipMode) {
                            if (rowHov.hovered) root.clipHoveredIndex = index
                            else if (root.clipHoveredIndex === index) root.clipHoveredIndex = -1
                        } else if (root.activeMode === "files") {
                            if (rowHov.hovered) root.fileHoveredIndex = index
                            else if (root.fileHoveredIndex === index) root.fileHoveredIndex = -1
                        }
                    }
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    hoverEnabled: true
                    onPositionChanged: (mouse) => resultsList.handleItemHover(index, mouse, this)
                    onExited: {
                        if (root.clipMode && root.clipHoveredIndex === index) root.clipHoveredIndex = -1
                        else if (root.activeMode === "files" && root.fileHoveredIndex === index) root.fileHoveredIndex = -1
                    }
                    onClicked: (mouse) => {
                        var isShift = Boolean(mouse.modifiers & Qt.ShiftModifier);
                        if (root.emojiMode) {
                            root.selectedActionIndex = 0
                            root.emojiSelectedIndex = index
                            root.emojiLaunchSelected()
                        } else if (root.clipMode) {
                            root.clipSelectedIndex = index
                            root.clipLaunchSelected(isShift)
                        } else if (root.activeMode === "windows") {
                            root.winSelectedIndex = index
                            root.winFocusSelected()
                        } else if (root.activeMode === "files") {
                            root.fileSelectedIndex = index
                            root.fileOpenSelected(isShift)
                        } else {
                            root.selectedActionIndex = 0
                            root.selectedIndex = index
                            root.launchSelected(isShift)
                        }
                    }
                }
                RowLayout {
                    visible: root.clipMode
                    anchors {
                        fill: parent
                        leftMargin: 14
                        rightMargin: 14
                    }
                    spacing: 10

                    // Color swatch (when valid CSS color and enabled)
                    Rectangle {
                        visible: AppService.clipboard_color_swatch && Boolean(modelData && !modelData.isImage && modelData.colorInfo)
                        Layout.preferredWidth: 18
                        Layout.preferredHeight: 18
                        Layout.alignment: Qt.AlignVCenter
                        radius: 5
                        color: "transparent"
                        clip: true
                        border.width: 1
                        border.color: (isSel && root.effectiveHighContrast)
                            ? Qt.rgba(Theme.textOn(Theme.accent).r, Theme.textOn(Theme.accent).g, Theme.textOn(Theme.accent).b, 0.35)
                            : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.22)

                        CheckerboardCanvas {
                            anchors.fill: parent
                            visible: Boolean(modelData && modelData.colorInfo && modelData.colorInfo.a < 0.999)
                            cellSize: 4
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 4
                            color: (modelData && modelData.colorInfo) ? modelData.colorInfo.colorStr : "transparent"
                        }
                    }

                    // Pin icon (pinned item without color swatch)
                    Image {
                        visible: Boolean(modelData && modelData.isPinned && !(AppService.clipboard_color_swatch && modelData.colorInfo))
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        Layout.alignment: Qt.AlignVCenter
                        source: Theme.iconsPath + "push-pin.svg"
                        sourceSize: Qt.size(16, 16)
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        layer.enabled: root._windowVisible && root.clipMode && Boolean(modelData && modelData.isPinned && !(AppService.clipboard_color_swatch && modelData.colorInfo))
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: isSel ? root.selectionFgColor(Theme.accent) : Theme.accent
                        }
                    }

                    // Image indicator icon
                    Image {
                        visible: Boolean(modelData && modelData.isImage)
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        Layout.alignment: Qt.AlignVCenter
                        source: Theme.iconsPath + "image.svg"
                        sourceSize: Qt.size(16, 16)
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        layer.enabled: root._windowVisible && root.clipMode && Boolean(modelData && modelData.isImage)
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: isSel ? root.selectionFgColor(Theme.accent) : Theme.accent
                        }
                    }

                    Text {
                        visible: Boolean(modelData && modelData.isImage)
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        text: "[" + I18n.t("launcher.clipboard.image_tag", "IMAGEN") + "  ·  " + root.formatImageMeta((modelData && modelData.meta) ? modelData.meta : "") + "]"
                        color: isSel ? root.selectionFgColor(Theme.accent) : Theme.accent
                        font { pixelSize: Theme.fontSizeSubheading; family: Theme.fontFamily; italic: true }
                        elide: Text.ElideRight
                        opacity: isSel ? 1.0 : 0.80
                    }

                    MenuMarqueeText {
                        visible: Boolean(!modelData || !modelData.isImage)
                        readonly property bool useHl: AppService.highlight_matches && root._activeClipQuery !== ""
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        height: implicitHeight
                        textFormat: useHl ? Text.StyledText : Text.PlainText
                        text: useHl
                            ? MatchUtils.highlightMatches((modelData && modelData.display) ? modelData.display : "", root._activeClipQuery, "substring", true, true, rowDelegate.hlAccentHex)
                            : ((modelData && modelData.display) ? modelData.display : "")
                        color: isSel ? root.selectionFgColor(Theme.accent) : Theme.text
                        pixelSize: Theme.fontSizeTitle
                        active: isSel && root._windowVisible
                        pauseDuration: 1500
                        msPerPx: 12
                        minDuration: 0
                        animateColor: true
                    }

                    // Pinned badge
                    Rectangle {
                        visible: Boolean(modelData && modelData.isPinned)
                        Layout.alignment: Qt.AlignVCenter
                        width: pinBadgeTxt.implicitWidth + 10
                        height: 18
                        radius: 5
                        color: (isSel && root.effectiveHighContrast)
                            ? Qt.rgba(Theme.textOn(Theme.accent).r, Theme.textOn(Theme.accent).g, Theme.textOn(Theme.accent).b, 0.20)
                            : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.16)
                        Text {
                            id: pinBadgeTxt
                            anchors.centerIn: parent
                            text: I18n.t("launcher.clipboard.pinned_badge", "Fijado")
                            color: isSel ? root.selectionFgColor(Theme.accent) : Theme.accent
                            font { pixelSize: Theme.fontSizeCaption; family: Theme.fontFamily; bold: true }
                        }
                    }

                    // Alt+1..0 badge (clipboard mode)
                    LauncherAltBadge {
                        active: root.clipMode && root._showAltBadge(rowDelegate.slotOffset)
                        slotOffset: rowDelegate.slotOffset
                        isSelected: rowDelegate.isSel
                        highContrast: root.effectiveHighContrast
                        rowSpacing: 10
                    }

                    Item {
                        id: clipDelBtn; z: 1
                        Layout.preferredWidth: 22
                        Layout.preferredHeight: 22
                        Layout.alignment: Qt.AlignVCenter
                        HoverHandler { id: delHov }
                        Image {
                            anchors.fill: parent
                            source: Theme.iconsPath + "delete.svg"
                            sourceSize: Qt.size(22, 22)
                            opacity: (isSel || delHov.hovered) ? 1.0 : 0.30
                            Behavior on opacity {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                NumberAnimation { duration: 160 }
                            }
                            layer.enabled: root._windowVisible && root.clipMode
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: isSel ? root.selectionFgColor(Theme.accent) : (delHov.hovered ? Theme.accent : Theme.muted) }
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: { root.clipSelectedIndex = index; root.clipDeleteSelected() }
                        }
                    }
                }
                // Focus-or-launch running indicator bar (flush left outside RowLayout so all icons stay aligned)
                Rectangle {
                    visible: root.activeMode === "apps"
                        && Boolean(modelData && !modelData.isCalc && !modelData.isBang && !modelData.isEmoji && !modelData.isWindow && !modelData.isFile)
                        && AppService.focus_or_launch
                        && Boolean(rowDelegate.runningWin)
                        && !(isSel && AppService.show_highlight_indicator)
                    z: 2
                    anchors {
                        left: parent.left
                        leftMargin: 4
                        verticalCenter: parent.verticalCenter
                    }
                    width: 3
                    height: 18
                    radius: 1.5
                    color: isSel ? root.selectionFgColor(Theme.accent) : Theme.accent
                }

                RowLayout {
                    visible: !root.clipMode
                    spacing: 12

                    anchors {
                        fill: parent
                        leftMargin: 14
                        rightMargin: 14
                    }

                    // App or Window icon
                    ClippingRectangle {
                        visible: Boolean(modelData && !modelData.isCalc && !modelData.isBang && !modelData.isEmoji && !modelData.isFile)
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        Layout.alignment: Qt.AlignVCenter
                        radius: GeneralConfig.iconRadius * width / 200
                        color: "transparent"

                        Image {
                            id: appIco

                            anchors.fill: parent
                            asynchronous: true
                            cache: true
                            smooth: true
                            mipmap: false
                            fillMode: Image.PreserveAspectFit
                            sourceSize: Qt.size(64, 64)
                            source: !modelData ? "" : (modelData.isWindow ? root.resolveWindowIcon(modelData) : root.resolveAppIcon(modelData))
                            visible: status === Image.Ready && paintedWidth > 0
                        }

                        Rectangle {
                            // fallback: sin source, nulo, o error
                            visible: appIco.source === "" || appIco.status === Image.Null || appIco.status === Image.Error || (appIco.status === Image.Ready && appIco.paintedWidth === 0)
                            anchors.fill: parent
                            radius: GeneralConfig.iconRadius * width / 200
                            color: Qt.hsva(Theme.accent.hsvHue, Math.min(1, Theme.accent.hsvSaturation * 0.55), Math.min(1, Theme.accent.hsvValue), 0.24)

                            Text {
                                anchors.centerIn: parent
                                text: {
                                    if (!modelData) return "?";
                                    if (modelData.isWindow) {
                                        var wl = modelData.appName || modelData.title || "?";
                                        return wl.charAt(0).toUpperCase();
                                    }
                                    return modelData.name ? modelData.name.charAt(0).toUpperCase() : "?";
                                }
                                color: Theme.accent

                                font {
                                    pixelSize: Theme.fontSizeSubheading
                                    bold: true
                                    family: Theme.fontFamily
                                }
                            }
                        }
                    }

                    // File / Folder icon
                    Item {
                        visible: Boolean(modelData && modelData.isFile)
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        Layout.alignment: Qt.AlignVCenter

                        Image {
                            anchors.centerIn: parent
                            width: 22
                            height: 22
                            source: (modelData && modelData.isFile)
                                ? (Theme.iconsPath + MatchUtils.fileIconForName(modelData.name || "", Boolean(modelData.isDir)))
                                : ""
                            sourceSize: Qt.size(22, 22)
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            layer.enabled: root._windowVisible && Boolean(modelData && modelData.isFile)
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: isSel
                                    ? root.selectionFgColor(Theme.accent)
                                    : (Boolean(modelData && modelData.isDir) ? Theme.accent : Theme.text)
                            }
                        }
                    }

                    // Ícono de Emoji
                    Item {
                        visible: Boolean(modelData && modelData.isEmoji === true)
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        Layout.alignment: Qt.AlignVCenter

                        Text {
                            anchors.centerIn: parent
                            text: (modelData && modelData.emoji) ? modelData.emoji : ""
                            font { pixelSize: Theme.fontSizeDisplay; family: Theme.fontFamily }
                        }
                    }

                    // Ícono de Bang (favicon cacheado o terminal.svg)
                    ClippingRectangle {
                        id: bangIcoItem
                        visible: Boolean(modelData && modelData.isBang && !modelData.isEmoji)
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        Layout.alignment: Qt.AlignVCenter
                        radius: GeneralConfig.iconRadius * width / 200
                        color: "transparent"

                        readonly property string _stableSource: {
                            if (!modelData || !modelData.isBang || modelData.isBangCommand || !modelData.bangIconPath) return ""
                            return "file://" + modelData.bangIconPath + "?v=" + AppService.faviconVersion
                        }

                        Image {
                            id: bangIco
                            anchors.fill: parent
                            asynchronous: true
                            cache: true
                            smooth: true
                            fillMode: Image.PreserveAspectCrop
                            sourceSize: Qt.size(28, 28)
                            source: bangIcoItem._stableSource
                            visible: !Boolean(modelData && modelData.isBangCommand) && status === Image.Ready && paintedWidth > 0
                        }

                        Rectangle {
                            visible: !bangIco.visible
                            anchors.fill: parent
                            radius: GeneralConfig.iconRadius * width / 200
                            color: Qt.hsva(Theme.accent.hsvHue, Math.min(1, Theme.accent.hsvSaturation * 0.55), Math.min(1, Theme.accent.hsvValue), 0.24)

                            Image {
                                anchors.centerIn: parent
                                width: 16
                                height: 16
                                source: Theme.iconsPath + "terminal.svg"
                                sourceSize: Qt.size(16, 16)
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                                layer.enabled: root._windowVisible && Boolean(modelData && modelData.isBang && !modelData.isEmoji) && !bangIco.visible
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: isSel ? root.selectionFgColor(Theme.accent) : Theme.accent
                                }
                            }
                        }
                    }

                    Image {
                        visible: Boolean(modelData && modelData.isCalc && !modelData.isEmoji)
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        Layout.alignment: Qt.AlignVCenter
                        source: Theme.iconsPath + "calculate.svg"
                        sourceSize: Qt.size(28, 28)
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: false
                        layer.enabled: root._windowVisible && Boolean(modelData && modelData.isCalc && !modelData.isEmoji)

                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: isSel ? root.selectionFgColor(Theme.accent) : Theme.accent
                        }
                    }

                    // Single-line text (Apps, Bang, Calc, Emoji)
                    MenuMarqueeText {
                        visible: Boolean(!modelData || (!modelData.isWindow && !modelData.isFile))
                        readonly property bool isAppRow: Boolean(modelData && !modelData.isCalc && !modelData.isBang && !modelData.isEmoji && !modelData.isWindow && !modelData.isFile)
                        readonly property bool useHl: isAppRow && AppService.highlight_matches && root._activeAppQuery !== ""
                        Layout.fillWidth: true
                        Layout.minimumWidth: 80
                        textFormat: useHl ? Text.StyledText : Text.PlainText
                        text: {
                            var raw = (modelData && modelData.name) ? modelData.name : "";
                            if (!useHl) return raw;
                            return MatchUtils.highlightMatches(raw, root._activeAppQuery, "substring", true, true, rowDelegate.hlAccentHex);
                        }
                        color: isSel ? root.selectionFgColor(Theme.accent) : Theme.text
                        pixelSize: Theme.fontSizeTitle
                        active: isSel && root._windowVisible
                        pauseDuration: 1500
                        msPerPx: 12
                        minDuration: 0
                        animateColor: true
                    }

                    // Two-line text (Window Switcher & File Search)
                    ColumnLayout {
                        visible: Boolean(modelData && (modelData.isWindow || modelData.isFile))
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 1

                        MenuMarqueeText {
                            readonly property string rawTitle: !modelData ? "" : (modelData.isWindow ? (modelData.title || "") : (modelData.name || ""))
                            readonly property string hlQuery: !modelData ? "" : (modelData.isWindow ? root._activeWindowQuery : root._activeFileHighlightQuery)
                            readonly property string hlMode: (!modelData || modelData.isWindow || root._fileIsRecursive) ? "substring" : "prefix"
                            readonly property bool hlTok: Boolean(!modelData || modelData.isWindow || root._fileIsRecursive)
                            readonly property bool useHl: AppService.highlight_matches && hlQuery !== ""
                            Layout.fillWidth: true
                            height: implicitHeight
                            textFormat: useHl ? Text.StyledText : Text.PlainText
                            text: useHl
                                ? MatchUtils.highlightMatches(rawTitle, hlQuery, hlMode, hlTok, true, rowDelegate.hlAccentHex)
                                : rawTitle
                            color: isSel ? root.selectionFgColor(Theme.accent) : Theme.text
                            pixelSize: (modelData && modelData.isFile && !root._fileIsRecursive) ? Theme.fontSizeTitle : Theme.fontSizeSubheading
                            active: isSel && root._windowVisible
                            pauseDuration: 1500
                            msPerPx: 12
                            minDuration: 0
                            animateColor: true
                        }

                        Text {
                            readonly property string capText: {
                                if (!modelData) return "";
                                if (modelData.isWindow) {
                                    var an = modelData.appName || "";
                                    var tt = modelData.title || "";
                                    return (an !== "" && an.toLowerCase() !== tt.toLowerCase()) ? an : "";
                                }
                                if (modelData.isFile) {
                                    return root._fileIsRecursive
                                        ? MatchUtils.shortenHomePath(modelData.parentPath || "", AppService.homeDir)
                                        : "";
                                }
                                return "";
                            }
                            visible: capText !== ""
                            Layout.fillWidth: true
                            text: capText
                            color: (isSel && root.effectiveHighContrast) ? Theme.textOn(Theme.accent) : Theme.muted
                            opacity: (isSel && root.effectiveHighContrast) ? 0.85 : 1.0
                            elide: (modelData && modelData.isFile) ? Text.ElideMiddle : Text.ElideRight
                            font { pixelSize: Theme.fontSizeCaption; family: Theme.fontFamily }
                        }
                    }

                    // Running WS N badge (Apps mode with focus_or_launch)
                    Rectangle {
                        visible: root.activeMode === "apps" && Boolean(rowDelegate.runningWin && rowDelegate.runningWin.workspaceId > 0) && !(isSel && root.selectedActionIndex > 0)
                        Layout.alignment: Qt.AlignVCenter
                        width: appWsText.implicitWidth + 10
                        height: 18
                        radius: 5
                        color: (isSel && root.effectiveHighContrast)
                            ? Qt.rgba(Theme.textOn(Theme.accent).r, Theme.textOn(Theme.accent).g, Theme.textOn(Theme.accent).b, 0.20)
                            : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)

                        Text {
                            id: appWsText
                            anchors.centerIn: parent
                            text: rowDelegate.runningWin
                                ? I18n.t("launcher.windows.ws_badge", "WS %1").replace("%1", String(rowDelegate.runningWin.workspaceId))
                                : ""
                            color: isSel ? root.selectionFgColor(Theme.accent) : Theme.accent
                            font { pixelSize: Theme.fontSizeCaption; family: Theme.fontFamilyMonospace; bold: true }
                        }
                    }

                    // Bang command type badge
                    Rectangle {
                        visible: Boolean(modelData && modelData.isBang && modelData.isBangCommand)
                        Layout.alignment: Qt.AlignVCenter
                        width: bangTypeText.implicitWidth + 10
                        height: 20
                        radius: 6
                        color: (isSel && root.effectiveHighContrast)
                            ? Qt.rgba(Theme.textOn(Theme.accent).r, Theme.textOn(Theme.accent).g, Theme.textOn(Theme.accent).b, 0.20)
                            : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.16)

                        Text {
                            id: bangTypeText
                            anchors.centerIn: parent
                            text: I18n.t("launcher.bang.type_command", "Comando")
                            color: isSel ? root.selectionFgColor(Theme.accent) : Theme.accent
                            font { pixelSize: Theme.fontSizeCaption; family: Theme.fontFamily; bold: true }
                        }
                    }

                    // Bang autocomplete hint chip
                    Rectangle {
                        visible: Boolean(modelData && modelData.isBang && modelData.isBangPartial)
                        Layout.alignment: Qt.AlignVCenter
                        width: bangTabText.implicitWidth + 10
                        height: 20
                        radius: 6
                        color: (isSel && root.effectiveHighContrast)
                            ? Qt.rgba(Theme.textOn(Theme.accent).r, Theme.textOn(Theme.accent).g, Theme.textOn(Theme.accent).b, 0.16)
                            : Theme.tint(Theme.text, 0.08)

                        Text {
                            id: bangTabText
                            anchors.centerIn: parent
                            text: "Tab · " + I18n.t("launcher.bang.autocomplete_hint", "Completar")
                            color: (isSel && root.effectiveHighContrast) ? Theme.textOn(Theme.accent) : Theme.muted
                            font { pixelSize: Theme.fontSizeCaption; family: Theme.fontFamily }
                        }
                    }

                    // Calc history badge
                    Rectangle {
                        visible: Boolean(modelData && modelData.isCalcHistory)
                        Layout.alignment: Qt.AlignVCenter
                        width: calcHistText.implicitWidth + 10
                        height: 20
                        radius: 6
                        color: (isSel && root.effectiveHighContrast)
                            ? Qt.rgba(Theme.textOn(Theme.accent).r, Theme.textOn(Theme.accent).g, Theme.textOn(Theme.accent).b, 0.16)
                            : Theme.tint(Theme.text, 0.08)

                        Text {
                            id: calcHistText
                            anchors.centerIn: parent
                            text: I18n.t("launcher.calc.history_label", "Historial")
                            color: (isSel && root.effectiveHighContrast) ? Theme.textOn(Theme.accent) : Theme.muted
                            font { pixelSize: Theme.fontSizeCaption; family: Theme.fontFamily }
                        }
                    }

                    // Window Switcher metadata (active dot + WS badge + monitor chip)
                    Row {
                        visible: Boolean(modelData && modelData.isWindow)
                        spacing: 6
                        Layout.alignment: Qt.AlignVCenter

                        Rectangle {
                            visible: Boolean(modelData && modelData.isActive)
                            anchors.verticalCenter: parent.verticalCenter
                            width: 7
                            height: 7
                            radius: 3.5
                            color: isSel ? root.selectionFgColor(Theme.accent) : Theme.success
                        }

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: winWsText.implicitWidth + 10
                            height: 20
                            radius: 6
                            color: (isSel && root.effectiveHighContrast)
                                ? Qt.rgba(Theme.textOn(Theme.accent).r, Theme.textOn(Theme.accent).g, Theme.textOn(Theme.accent).b, 0.22)
                                : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.16)
                            Text {
                                id: winWsText
                                anchors.centerIn: parent
                                text: (modelData && modelData.wsLabel !== undefined)
                                    ? I18n.t("launcher.windows.ws_badge", "WS %1").replace("%1", String(modelData.wsLabel))
                                    : ""
                                color: isSel ? root.selectionFgColor(Theme.accent) : Theme.accent
                                font { pixelSize: Theme.fontSizeCaption; family: Theme.fontFamilyMonospace; bold: true }
                            }
                        }

                        Rectangle {
                            visible: (Quickshell.screens && Quickshell.screens.length > 1) && Boolean(modelData && modelData.monitorName !== undefined && modelData.monitorName !== "")
                            anchors.verticalCenter: parent.verticalCenter
                            width: winMonText.implicitWidth + 10
                            height: 20
                            radius: 6
                            color: (isSel && root.effectiveHighContrast)
                                ? Qt.rgba(Theme.textOn(Theme.accent).r, Theme.textOn(Theme.accent).g, Theme.textOn(Theme.accent).b, 0.16)
                                : Theme.tint(Theme.text, 0.08)
                            Text {
                                id: winMonText
                                anchors.centerIn: parent
                                text: (modelData && modelData.monitorName) ? modelData.monitorName : ""
                                color: (isSel && root.effectiveHighContrast) ? Theme.textOn(Theme.accent) : Theme.muted
                                font { pixelSize: Theme.fontSizeCaption; family: Theme.fontFamilyMonospace }
                            }
                        }
                    }

                    // App action pills (.desktop actions + Quick Actions)
                    Row {
                        visible: root.activeMode === "apps" && rowDelegate.rowActions.length > 0
                        spacing: 6
                        Layout.alignment: Qt.AlignVCenter

                        Repeater {
                            model: rowDelegate.rowActions
                            delegate: Rectangle {
                                id: actionBtn
                                required property var modelData
                                required property int index
                                readonly property bool isFocused: rowDelegate.isSel && root.selectedActionIndex === (index + 1)
                                readonly property bool isPinnedAction: Boolean(modelData && modelData.kind === "dock_pin" && modelData.pinned)
                                readonly property bool isActive: actionHov.hovered || isFocused
                                readonly property color pillFg: (rowDelegate.isSel && root.effectiveHighContrast)
                                    ? Theme.textOn(Theme.accent)
                                    : ((actionBtn.isActive || actionBtn.isPinnedAction) ? Theme.accent : Theme.text)

                                height: 24
                                width: isActive ? Math.min(180, 24 + actionNameText.implicitWidth + 14) : 24
                                radius: Math.min(12, AppService.effectiveHighlightRadius)
                                color: (rowDelegate.isSel && root.effectiveHighContrast)
                                    ? Qt.rgba(pillFg.r, pillFg.g, pillFg.b, (isActive || isPinnedAction) ? 0.24 : 0.14)
                                    : ((isActive || isPinnedAction)
                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, isActive ? 0.22 : 0.14)
                                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10))
                                clip: true

                                Behavior on width {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    SpringAnimation {
                                        spring: 6.5
                                        damping: 0.65
                                        mass: 0.50
                                        epsilon: 0.25
                                    }
                                }
                                Behavior on color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 150 }
                                }

                                HoverHandler { id: actionHov }

                                Row {
                                    id: actionContent
                                    anchors {
                                        left: parent.left
                                        leftMargin: 5
                                        verticalCenter: parent.verticalCenter
                                    }
                                    spacing: 6

                                    Item {
                                        width: 14; height: 14
                                        anchors.verticalCenter: parent.verticalCenter

                                        Image {
                                            anchors.fill: parent
                                            source: Theme.iconsPath + ((actionBtn.modelData && actionBtn.modelData.icon) ? actionBtn.modelData.icon : "play.svg")
                                            sourceSize: Qt.size(14, 14)
                                            opacity: (actionBtn.isActive || actionBtn.isPinnedAction) ? 1.0 : 0.65
                                            Behavior on opacity {
                                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                                NumberAnimation { duration: 150 }
                                            }
                                            layer.enabled: root._windowVisible
                                            layer.effect: MultiEffect {
                                                colorization: 1.0
                                                colorizationColor: actionBtn.pillFg
                                            }
                                        }

                                        Text {
                                            visible: Boolean(actionBtn.modelData && actionBtn.modelData.kind === "desktop")
                                            anchors.bottom: parent.bottom
                                            anchors.right: parent.right
                                            anchors.bottomMargin: -4
                                            anchors.rightMargin: -1
                                            text: (actionBtn.modelData && actionBtn.modelData.desktopIndex !== undefined)
                                                ? String(actionBtn.modelData.desktopIndex + 1)
                                                : String(actionBtn.index + 1)
                                            font { pixelSize: Theme.fontSizeCaption; bold: true; family: Theme.fontFamily }
                                            color: actionBtn.pillFg
                                            Behavior on color {
                                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                                ColorAnimation { duration: 150 }
                                            }
                                        }
                                    }

                                    Text {
                                        id: actionNameText
                                        visible: actionBtn.width > 28
                                        width: Math.min(implicitWidth, 140)
                                        opacity: Math.max(0.0, Math.min(1.0, (actionBtn.width - 24) / 36))
                                        text: (actionBtn.modelData && actionBtn.modelData.name) ? actionBtn.modelData.name : ""
                                        color: (rowDelegate.isSel && root.effectiveHighContrast) ? Theme.textOn(Theme.accent) : Theme.accent
                                        font { pixelSize: Theme.fontSizeBody; family: Theme.fontFamily; bold: true }
                                        elide: Text.ElideRight
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.executeRowAction(actionBtn.modelData)
                                }
                            }
                        }
                    }

                    Row {
                        visible: Boolean(modelData && modelData.isEmoji === true && modelData.supportsSkinTone === true)
                        spacing: 6
                        Layout.alignment: Qt.AlignVCenter

                        Repeater {
                            model: (emojiDataLoader.item && emojiDataLoader.item.skinToneModifiers) ? emojiDataLoader.item.skinToneModifiers : []
                            delegate: Rectangle {
                                id: skinBtn
                                required property var modelData
                                required property int index
                                readonly property string variantEmoji: (emojiDataLoader.item && rowDelegate.modelData && rowDelegate.modelData.emoji)
                                    ? emojiDataLoader.item.applySkinTone(rowDelegate.modelData.emoji, modelData)
                                    : ""
                                readonly property string skinName: (root.skinToneNames && index < root.skinToneNames.length) ? root.skinToneNames[index] : ""
                                readonly property bool isFocused: rowDelegate.isSel && root.selectedActionIndex === (index + 1)
                                readonly property bool isActive: skinHov.hovered || isFocused
                                readonly property color skinFg: (rowDelegate.isSel && root.effectiveHighContrast) ? Theme.textOn(Theme.accent) : Theme.accent

                                height: 24
                                width: isActive ? Math.min(160, 26 + skinNameText.implicitWidth + 14) : 26
                                radius: Math.min(12, AppService.effectiveHighlightRadius)
                                color: (rowDelegate.isSel && root.effectiveHighContrast)
                                    ? Qt.rgba(skinFg.r, skinFg.g, skinFg.b, isActive ? 0.24 : 0.14)
                                    : (isActive
                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10))
                                clip: true

                                Behavior on width {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    SpringAnimation {
                                        spring: 6.5
                                        damping: 0.65
                                        mass: 0.50
                                        epsilon: 0.25
                                    }
                                }
                                Behavior on color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                     ColorAnimation { duration: 150 }
                                }

                                HoverHandler { id: skinHov }

                                Row {
                                    id: skinContent
                                    anchors {
                                        left: parent.left
                                        leftMargin: 4
                                        verticalCenter: parent.verticalCenter
                                    }
                                    spacing: 4

                                    Item {
                                        width: 18
                                        height: 18
                                        anchors.verticalCenter: parent.verticalCenter

                                        Text {
                                            anchors.centerIn: parent
                                            text: skinBtn.variantEmoji
                                            font { pixelSize: Theme.fontSizeSubheading; family: Theme.fontFamily }
                                        }
                                    }

                                    Text {
                                        id: skinNameText
                                        visible: skinBtn.width > 28
                                        opacity: Math.max(0.0, Math.min(1.0, (skinBtn.width - 26) / 30))
                                        text: skinBtn.skinName
                                        color: skinBtn.skinFg
                                        font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily; bold: true }
                                        elide: Text.ElideRight
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.emojiSelectedIndex = rowDelegate.rowIndex
                                        root.emojiLaunchSelected(skinBtn.variantEmoji)
                                    }
                                }
                            }
                        }
                    }

                    // Discrete Dock Pin/Unpin button
                    Rectangle {
                        id: dockPinBtn
                        readonly property string cleanAppId: (modelData && modelData.id) ? String(modelData.id).trim().replace(/\.desktop$/i, "") : ""
                        readonly property bool isAppRow: AppService.show_dock_pin_button && !root.emojiMode && !root.clipMode && root.activeMode === "apps" && cleanAppId !== "" && Boolean(!modelData.isVirtual && !modelData.isCalc && !modelData.isBang && !modelData.isEmoji && !modelData.isWindow && !modelData.isFile)
                        readonly property bool isDockPinned: isAppRow && DockConfig.isPinned(cleanAppId)
                        readonly property bool showBtn: isAppRow && (rowHov.hovered || dockPinHov.hovered || isDockPinned)

                        visible: showBtn
                        Layout.preferredWidth: 24
                        Layout.preferredHeight: 24
                        Layout.alignment: Qt.AlignVCenter
                        radius: Math.min(12, AppService.effectiveHighlightRadius)
                        color: (dockPinHov.hovered || isDockPinned)
                            ? ((rowDelegate.isSel && root.effectiveHighContrast)
                                ? Qt.rgba(Theme.textOn(Theme.accent).r, Theme.textOn(Theme.accent).g, Theme.textOn(Theme.accent).b, 0.22)
                                : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, dockPinHov.hovered ? 0.22 : 0.14))
                            : "transparent"

                        Behavior on color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 120 }
                        }

                        HoverHandler { id: dockPinHov }

                        Image {
                            anchors.centerIn: parent
                            width: 14
                            height: 14
                            source: Theme.iconsPath + "dock.svg"
                            sourceSize: Qt.size(14, 14)
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            opacity: (dockPinBtn.isDockPinned || dockPinHov.hovered) ? 1.0 : 0.55
                            Behavior on opacity {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                NumberAnimation { duration: 120 }
                            }
                            layer.enabled: visible && root._windowVisible
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: (rowDelegate.isSel && root.effectiveHighContrast)
                                    ? Theme.textOn(Theme.accent)
                                    : (dockPinBtn.isDockPinned || dockPinHov.hovered ? Theme.accent : Theme.muted)
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            preventStealing: true
                            onClicked: function(mouse) {
                                mouse.accepted = true
                                var appId = dockPinBtn.cleanAppId
                                if (!appId) return
                                if (DockConfig.isPinned(appId)) {
                                    DockConfig.unpin(appId)
                                } else {
                                    DockConfig.pin(appId)
                                }
                                root._actionsVersion++
                            }
                        }
                    }

                    // Alt+1..0 number shortcut badge
                    LauncherAltBadge {
                        active: !root.clipMode && root._showAltBadge(rowDelegate.slotOffset)
                        slotOffset: rowDelegate.slotOffset
                        isSelected: rowDelegate.isSel
                        highContrast: root.effectiveHighContrast
                        rowSpacing: 12
                    }
                }

            }

            }

        }

    }

    // Preview flotante unificado (clipboard: imagen / color / texto largo; files: imagen al hacer hover)
    LauncherPreviewPopup {
        id: previewPopup
        shell: root.shell
        active: root._ownsShell && root._activeLen > 0 && (
            root.clipMode || (root.activeMode === "files" && root.filePreviewImagePath !== "")
        )
        ready: root.clipMode
            ? root._clipPreviewReady
            : (root.activeMode === "files" && Boolean(root.shell && root.shell.windowVisible && !root.shell.isClosing))
        mode: root.activeMode === "files" ? "image" : root.activePreviewMode
        imageSource: root.activeMode === "files"
            ? (root.filePreviewImagePath !== "" ? root._encodeFileUrl(root.filePreviewImagePath) : "")
            : root.activePreviewSource
        textContent: root.activeMode === "files" ? "" : root.activePreviewText
        title: root.activeMode === "files" ? "" : root.activePreviewTitle
        subtitle: root.activeMode === "files" ? "" : root.activePreviewSubtitle
        swatchColor: root.activeMode === "files" ? "transparent" : root.activePreviewColor
        position: _clipConf.previewPosition
        previewWidth: _clipConf.previewWidth
        previewHeight: _clipConf.previewHeight
        bgOpacity: AppService.effectiveBgOpacity
        bodyOpacity: root._bodyOpacity
    }

    Component.onDestruction: {
        searchDebounceTimer.stop()
        calcDebounce.stop()
        fileRecursiveDebounce.stop()
        clipCooldownTimer.stop()
        directPasteTimer.stop()
        emojiUnloadTimer.stop()
        if (qalcProc.running)               qalcProc.running               = false
        if (lockCheck.running)              lockCheck.running              = false
        if (lockWatcher.running)            lockWatcher.running            = false
        if (clipListProc.running)           clipListProc.running           = false
        if (clipPreviewDecoder.running)     clipPreviewDecoder.running     = false
        if (clipTextPreviewDecoder.running) clipTextPreviewDecoder.running = false
        if (clipPinDecoderProc.running)     clipPinDecoderProc.running     = false
        if (fileListProc.running)           fileListProc.running           = false
        if (fileSearchProc.running)         fileSearchProc.running         = false
    }
}
