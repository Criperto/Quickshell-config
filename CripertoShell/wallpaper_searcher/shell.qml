// shell.qml — ShellRoot del módulo wallpaper_searcher.
//
// Soporta 2 modos según WallpaperSearcherConfig.searcherWindowMode:
//   window     → FloatingWindow (XDG toplevel normal)
//   panel-left / panel-right → PanelWindow layer-shell con slide lateral
//
// Lanzar:  qs --no-duplicate -p ~/.config/quickshell/wallpaper_searcher/shell.qml

import "."
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

ShellRoot {
    id: shellRoot
    settings.watchFiles: false

    readonly property string lockFile: {
        var runtimeDir = Quickshell.env("XDG_RUNTIME_DIR");
        if (runtimeDir) return runtimeDir + "/qs-wallpaper-searcher.lock";
        var user = Quickshell.env("USER") || "user";
        return "/dev/shm/qs-wallpaper-searcher-" + user + ".lock";
    }
    readonly property string winTitle: "qs-wallpaper-searcher"

    // Monitor activo y dimensiones lógicas escaladas
    readonly property var  activeMonitor:    Hyprland.focusedMonitor ?? null
    readonly property real monScale:         (activeMonitor && activeMonitor.scale > 0) ? activeMonitor.scale : 1.0
    readonly property real monLogicalWidth:  activeMonitor ? (activeMonitor.width / monScale) : 1920
    readonly property real monLogicalHeight: activeMonitor ? (activeMonitor.height / monScale) : 1080

    readonly property int  cardW:            Math.min(720, Math.round(monLogicalWidth * 0.90))
    readonly property int  cardH:            Math.min(860, Math.round(monLogicalHeight * 0.88))

    // ── Lock + toggle (PID-aware, mode-aware) ────────────────────────────
    Process {
        id: lockCheck
        running: WallpaperSearcherConfig._loaded
        command: ["/bin/sh", "-c",
            "L='" + lockFile + "'; " +
            "CFG_DIR=\"${XDG_CONFIG_HOME:-$HOME/.config}/cripertoshell\"; " +
            "MODE=$(grep -oP '(?<=(?:searcherWindowMode|windowMode|animeWindowMode) = )\\S+' \"$CFG_DIR/wallpaper_searcher.conf\" 2>/dev/null || echo window); " +
            "if [ -f \"$L\" ] && PID=$(cat \"$L\" 2>/dev/null) && [ -n \"$PID\" ] " +
            "&& kill -0 \"$PID\" 2>/dev/null && grep -q 'wallpaper_searcher/shell.qml' \"/proc/$PID/cmdline\" 2>/dev/null; then " +
            "  if [ \"$MODE\" = window ]; then " +
            "    WIN=$(hyprctl clients -j 2>/dev/null | jq -r --arg P \"$PID\" " +
            "      '.[] | select(.pid == ($P|tonumber)) | \"\\(.address) \\(.workspace.id)\"' | head -1); " +
            "    if [ -z \"$WIN\" ]; then " +
            "      AGE=$(( $(date +%s) - $(date -r \"$L\" +%s 2>/dev/null || echo 0) )); " +
            "      if [ \"$AGE\" -lt 3 ]; then echo exists; " +
            "      else kill -TERM \"$PID\" 2>/dev/null; sleep 0.1; echo \"$PPID\" > \"$L\"; echo new; fi; " +
            "    else " +
            "      WA=$(echo \"$WIN\" | awk '{print $1}'); " +
            "      WW=$(echo \"$WIN\" | awk '{print $2}'); " +
            "      AW=$(hyprctl activeworkspace -j 2>/dev/null | jq -r '.id'); " +
            "      if [ \"$WW\" = \"$AW\" ]; then rm -f \"$L\"; " +
            "      else hyprctl dispatch \"hl.dsp.window.move({workspace=$AW,window=\\\"address:$WA\\\"})\" >/dev/null; " +
            "        hyprctl dispatch \"hl.dsp.focus({window=\\\"address:$WA\\\"})\" >/dev/null; fi; " +
            "      echo exists; " +
            "    fi; " +
            "  else " +
            "    rm -f \"$L\"; echo exists; " +
            "  fi; " +
            "else echo \"$PPID\" > \"$L\"; echo new; fi"]
        stdout: SplitParser {
            onRead: line => {
                const t = line.trim()
                if (t === "exists") Qt.quit()
                else if (t === "new") showDelayTimer.start()
            }
        }
    }

    Timer {
        id: showDelayTimer
        interval: 100
        repeat: false
        property bool _fired: false
        onTriggered: _fired = true
    }

    Process {
        id: lockRemove
        command: ["/bin/sh", "-c", "rm -f '" + lockFile + "'"]
        running: false
        onRunningChanged: if (!running) Qt.quit()
    }

    FileView {
        id: lockWatcher
        path: shellRoot.lockFile
        watchChanges: true
        property bool loadedOnce: false
        onLoaded: loadedOnce = true
        onLoadFailed: {
            if (loadedOnce) {
                lockWatcher.watchChanges = false
                if (winLoader.item && typeof winLoader.item.closePanel === "function") {
                    winLoader.item.closePanel()
                } else {
                    lockRemove.running = true
                }
            }
        }
        onFileChanged: reload()
    }

    // ── Selector de ventana ──────────────────────────────────────────────
    Loader {
        id: winLoader
        active: showDelayTimer._fired
        sourceComponent: WallpaperSearcherConfig.searcherWindowMode === "window"
            ? floatWinComp : panelWinComp
    }

    // ── Modo ventana (FloatingWindow XDG toplevel) ───────────────────────
    Component {
        id: floatWinComp

        FloatingWindow {
            title:          shellRoot.winTitle
            implicitWidth:  shellRoot.cardW
            implicitHeight: shellRoot.cardH
            minimumSize:    Qt.size(
                                Math.min(592, Math.round(shellRoot.monLogicalWidth * 0.50)),
                                Math.min(505, Math.round(shellRoot.monLogicalHeight * 0.50))
                            )
            color:          "transparent"
            visible:        true

            property bool _wasShown: false

            onVisibleChanged: {
                if (visible) {
                    _wasShown = true
                } else if (_wasShown) {
                    lockRemove.running = true
                }
            }

            Component.onDestruction: {
                if (_wasShown) lockRemove.running = true
            }

            WallpaperSearcherContent {
                anchors.fill: parent
                onCloseRequested: lockRemove.running = true
            }
        }
    }

    // ── Modo panel (PanelWindow layer-shell con slide lateral) ───────────
    Component {
        id: panelWinComp

        PanelWindow {
            id: panelWin

            WlrLayershell.layer:         WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            WlrLayershell.namespace:     shellRoot.winTitle
            exclusionMode:               ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"

            property bool _panelOpen: false

            Component.onCompleted: openTimer.start()
            Component.onDestruction: lockRemove.running = true

            Timer { id: openTimer;  interval: 60;  onTriggered: panelWin._panelOpen = true }
            Timer { id: closeTimer; interval: 400; onTriggered: lockRemove.running = true }

            function closePanel() {
                _panelOpen = false
                closeTimer.start()
            }

            // Backdrop click-outside cierra
            MouseArea {
                anchors.fill: parent
                onClicked: panelWin.closePanel()
            }

            // Tarjeta lateral animada
            Item {
                id: panelCard
                anchors.top:    parent.top
                anchors.bottom: parent.bottom
                width: shellRoot.cardW

                // Ancla según el lado elegido
                anchors.left:  WallpaperSearcherConfig.searcherWindowMode === "panel-left"  ? parent.left  : undefined
                anchors.right: WallpaperSearcherConfig.searcherWindowMode === "panel-right" ? parent.right : undefined

                // Offset de entrada: empieza fuera de pantalla, anima a 0
                anchors.leftMargin: WallpaperSearcherConfig.searcherWindowMode === "panel-left"
                    ? (panelWin._panelOpen ? 0 : -shellRoot.cardW) : 0
                anchors.rightMargin: WallpaperSearcherConfig.searcherWindowMode === "panel-right"
                    ? (panelWin._panelOpen ? 0 : -shellRoot.cardW) : 0

                Behavior on anchors.leftMargin  {
                    enabled: Theme.animationsEnabled
                     NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
                Behavior on anchors.rightMargin {
                    enabled: Theme.animationsEnabled
                     NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }

                // Absorbe clics para que no lleguen al backdrop
                MouseArea { anchors.fill: parent; z: -1 }

                WallpaperSearcherContent {
                    anchors.fill: parent
                    squareSide: WallpaperSearcherConfig.searcherWindowMode === "panel-left" ? "left" : "right"
                    onCloseRequested: panelWin.closePanel()
                }
            }
        }
    }
}
