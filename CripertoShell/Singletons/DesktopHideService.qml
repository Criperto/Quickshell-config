// DesktopHideService.qml — Oculta y restaura temporalmente las ventanas en Hyprland
// moviendo cada monitor a un workspace vacío con opacidad de ventana en 0.0.
// Reutilizado por WallpaperSelector y WelcomeOverlay.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import CripertoShell 1.0

Singleton {
    id: root

    property bool windowsHidden: false
    property var savedWorkspacesByMonitor: ({})
    property string savedFocusedMonitor: ""

    function getEmptyWorkspaceForMonitor(monName, monIndex) {
        var occupied = (typeof HyprlandEvents !== "undefined" && HyprlandEvents.getOccupiedWorkspacesMap)
            ? (HyprlandEvents.getOccupiedWorkspacesMap() || {})
            : {};
        var assigned = (typeof OverviewState !== "undefined" && OverviewState.workspaceMonitors)
            ? OverviewState.workspaceMonitors
            : {};
        var connectedMonNames = {};
        var mons = (typeof Hyprland !== "undefined" && Hyprland.monitors && Hyprland.monitors.values)
            ? Hyprland.monitors.values
            : [];
        for (var i = 0; i < mons.length; i++) {
            if (mons[i] && mons[i].name) connectedMonNames[mons[i].name] = true;
        }

        var maxAssigned = 10;
        for (var wsIdStr in assigned) {
            var targetMon = assigned[wsIdStr];
            if (connectedMonNames[targetMon]) {
                var wId = parseInt(wsIdStr, 10);
                if (!isNaN(wId) && wId > maxAssigned) {
                    maxAssigned = wId;
                }
            }
        }

        var candidate = maxAssigned + 1 + (monIndex || 0);
        while (occupied[candidate] || (assigned[candidate] && connectedMonNames[assigned[candidate]])) {
            candidate++;
        }
        return candidate;
    }

    function execHyprlandLua(luaCode) {
        if (!luaCode || luaCode.trim() === "") return;
        Quickshell.execDetached(["hyprctl", "eval", luaCode]);
    }

    function hideWindows(): string {
        var focusedMon = (typeof Hyprland !== "undefined" && Hyprland.focusedMonitor && Hyprland.focusedMonitor.name)
            ? Hyprland.focusedMonitor.name
            : ((Quickshell.screens && Quickshell.screens.length > 0 && Quickshell.screens[0]) ? Quickshell.screens[0].name : "");

        if (root.windowsHidden) {
            return root.savedFocusedMonitor !== "" ? root.savedFocusedMonitor : focusedMon;
        }

        var savedWs = {};
        var mons = (typeof Hyprland !== "undefined" && Hyprland.monitors && Hyprland.monitors.values)
            ? Hyprland.monitors.values
            : [];
        var luaParts = [
            "hl.config({ decoration = { active_opacity = 0.0, inactive_opacity = 0.0 } })"
        ];

        for (var i = 0; i < mons.length; i++) {
            if (mons[i] && mons[i].name) {
                var curId = (mons[i].activeWorkspace && mons[i].activeWorkspace.id) ? mons[i].activeWorkspace.id : 1;
                savedWs[mons[i].name] = curId;
                var emptyWs = root.getEmptyWorkspaceForMonitor(mons[i].name, i);
                luaParts.push("hl.dispatch(hl.dsp.focus({ monitor = '" + mons[i].name + "' }))");
                luaParts.push("hl.dispatch(hl.dsp.focus({ workspace = " + emptyWs + " }))");
            }
        }

        if (focusedMon !== "") {
            luaParts.push("hl.dispatch(hl.dsp.focus({ monitor = '" + focusedMon + "' }))");
        }

        root.savedFocusedMonitor = focusedMon;
        root.savedWorkspacesByMonitor = savedWs;
        root.windowsHidden = true;
        root.execHyprlandLua(luaParts.join("; "));
        return focusedMon;
    }

    function restoreWindows() {
        if (!root.windowsHidden) return;

        if (typeof HyprlandConfig !== "undefined" && HyprlandConfig.snapWindowMove) {
            HyprlandConfig.snapWindowMove();
        }

        var actOp = (typeof HyprlandConfig !== "undefined" && typeof HyprlandConfig.activeOpacity === "number")
            ? HyprlandConfig.activeOpacity
            : 1.0;
        var inactOp = (typeof HyprlandConfig !== "undefined" && typeof HyprlandConfig.inactiveOpacity === "number")
            ? HyprlandConfig.inactiveOpacity
            : 1.0;

        var mons = (typeof Hyprland !== "undefined" && Hyprland.monitors && Hyprland.monitors.values)
            ? Hyprland.monitors.values
            : [];
        var luaParts = [
            "hl.config({ decoration = { active_opacity = " + actOp + ", inactive_opacity = " + inactOp + " } })"
        ];

        for (var i = 0; i < mons.length; i++) {
            var mName = mons[i] ? mons[i].name : "";
            if (mName && root.savedWorkspacesByMonitor[mName]) {
                luaParts.push("hl.dispatch(hl.dsp.focus({ monitor = '" + mName + "' }))");
                luaParts.push("hl.dispatch(hl.dsp.focus({ workspace = " + root.savedWorkspacesByMonitor[mName] + " }))");
            }
        }

        if (root.savedFocusedMonitor !== "") {
            luaParts.push("hl.dispatch(hl.dsp.focus({ monitor = '" + root.savedFocusedMonitor + "' }))");
        }

        root.windowsHidden = false;
        root.savedWorkspacesByMonitor = ({});
        root.savedFocusedMonitor = "";
        root.execHyprlandLua(luaParts.join("; "));
    }

    Component.onDestruction: {
        if (root.windowsHidden) {
            root.restoreWindows();
        }
    }
}
