// GeneralConfig.qml — singleton de configuración general de la interfaz de Quickshell.
//
// Lee ~/.config/quickshell/config/general.conf vía ConfigBinder.
// Si el archivo no existe se crea con defaults. watchChanges → reload live.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0
Singleton {
    id: root

    // Schema declarativo
    readonly property var schema: [
        { header: I18n.t("config.general.header_appearance"),
          key: "panelOpacity", type: "int", min: 10, max: 100, default: 80,
          suffix: " %",
          label: I18n.t("config.general.panel_opacity"),
          comment: I18n.t("config.general.panel_opacity_comment") },
        { key: "osdOpacity", type: "int", min: 0, max: 100, default: 75,
          suffix: " %",
          label: I18n.t("config.general.osd_opacity"),
          comment: I18n.t("config.general.osd_opacity_comment") },
        { key: "osdRadius", type: "int", min: -1, max: 25, default: -1,
          syncFrom: "Hyprland", suffix: " px",
          label: I18n.t("config.general.osd_radius"),
          comment: I18n.t("config.general.osd_radius_comment") },
        { key: "osdEdgeGap", type: "int", min: -1, max: 80, default: -1,
          syncFrom: "Hyprland", suffix: " px",
          label: I18n.t("config.general.osd_edge_gap"),
          comment: I18n.t("config.general.osd_edge_gap_comment") },
        { key: "appletOpacity", type: "int", min: 0, max: 100, default: 75,
          suffix: " %",
          label: I18n.t("config.general.applet_opacity"),
          comment: I18n.t("config.general.applet_opacity_comment") },
        { key: "hideScrollbars", type: "bool", default: true,
          label: I18n.t("config.general.hide_scrollbars"),
          comment: I18n.t("config.general.hide_scrollbars_comment") },
        { key: "iconRadius", type: "int", min: 0, max: 100, default: 45,
          label: I18n.t("config.general.icon_radius"),
          comment: I18n.t("config.general.icon_radius_comment") },
        { key: "classicThisPc", type: "bool", default: false,
          label: I18n.t("config.general.classic_thispc"),
          comment: I18n.t("config.general.classic_thispc_comment") },
        { header: I18n.t("config.general.header_game_overlay", "Game Overlay"),
          key: "gameOverlayRight", type: "bool", default: false,
          label: I18n.t("config.general.game_overlay_right", "Game Overlay a la derecha"),
          comment: I18n.t("config.general.game_overlay_right_comment", "Ubica la barra lateral y los paneles del Game Overlay en el lateral derecho de la pantalla en lugar del izquierdo") },
        { header: I18n.t("config.general.header_power_menu", "Menú de sesión"),
          key: "powerKeyDoublePressConfirm", type: "bool", default: false,
          label: I18n.t("config.general.power_key_double_press_confirm", "Confirmar con segunda pulsación del botón físico"),
          comment: I18n.t("config.general.power_key_double_press_confirm_comment", "Si está activo, presionar el botón físico de apagado o suspensión una segunda vez mientras espera confirmación ejecuta la acción de inmediato") },
        { header: I18n.t("config.general.header_privacy"),
          key: "privacyAuditEnabled", type: "bool", default: true,
          label: I18n.t("config.general.privacy_audit_enabled"),
          comment: I18n.t("config.general.privacy_audit_enabled_comment") },
        { header: I18n.t("config.general.header_screenshots"),
          key: "screenshotDir", type: "directory",
          default: root.localizedScreenshotDir(),
          label: I18n.t("config.general.screenshot_dir"),
          comment: I18n.t("config.general.screenshot_dir_comment") },
    ]

    // Properties tunables
    property int panelOpacity: 80
    property int osdOpacity: 75
    property int osdRadius: -1
    property int osdEdgeGap: -1
    property int appletOpacity: 75
    property bool hideScrollbars: true
    property int iconRadius: 45
    property bool classicThisPc: false
    property bool gameOverlayRight: false
    property bool powerKeyDoublePressConfirm: false
    property bool privacyAuditEnabled: true
    property string screenshotDir: "$XDG_PICTURES_DIR/screenshots"

    readonly property bool effectiveClassicThisPc: classicThisPc || GamemodeService.gamemodeActive
    readonly property real effectiveAppletOpacity: GamemodeService.gamemodeActive ? 1.0 : (appletOpacity / 100.0)

    readonly property int effectiveOsdRadius: {
        if (osdRadius === -1) {
            return HyprlandConfig.rounding
        }
        return Math.max(0, osdRadius)
    }

    readonly property int effectiveOsdEdgeGap: {
        if (osdEdgeGap === -1) {
            return HyprlandConfig.gapsOut
        }
        return Math.max(0, osdEdgeGap)
    }

    // Sincronización bidireccional con game_overlay.conf del Game Overlay
    readonly property string sideConfPath: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/cripertoshell/game_overlay.conf"
    property bool _syncingSideConf: false

    FileView {
        id: sideConfFile
        path: root.sideConfPath
        watchChanges: true
        preload: true
        printErrors: false
        onLoaded: root._applySideConf(text())
        onFileChanged: reload()
        onLoadFailed: function(error) {
            if (!root._syncingSideConf) {
                root._writeSideConf(root.gameOverlayRight)
            }
        }
    }

    function _applySideConf(txt) {
        if (!txt) return
        var lines = txt.split("\n")
        for (var i = 0; i < lines.length; i++) {
            var line = lines[i].replace(/#.*$/, "").trim()
            if (!line) continue
            var eq = line.indexOf("=")
            if (eq < 0) continue
            var key = line.substring(0, eq).trim()
            var val = line.substring(eq + 1).trim()
            if (key === "side") {
                var isRight = (val === "right")
                if (root.gameOverlayRight !== isRight) {
                    root._syncingSideConf = true
                    root.gameOverlayRight = isRight
                    root._syncingSideConf = false
                }
                break
            }
        }
    }

    Process {
        id: writeSideConfProc
        running: false
    }

    function _writeSideConf(isRight) {
        if (root._syncingSideConf) return
        var sideStr = isRight ? "right" : "left"
        var cmd = "FILE='" + root.sideConfPath + "'; " +
            "mkdir -p \"$(dirname \"$FILE\")\"; " +
            "if [ -f \"$FILE\" ]; then " +
            "  sed -i 's/^side[[:space:]]*=.*/side = " + sideStr + "/' \"$FILE\"; " +
            "else " +
            "  printf '# Game Overlay config\\nside = " + sideStr + "\\n' > \"$FILE\"; " +
            "fi"
        writeSideConfProc.command = ["bash", "-c", cmd]
        writeSideConfProc.running = true
    }

    onGameOverlayRightChanged: {
        if (!_syncingSideConf) {
            _writeSideConf(gameOverlayRight)
        }
    }

    // Sincronización de Opacidad en Temas Externos (GTK y Qt)
    readonly property string applyWindowOpacityScript: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/CripertoShell/scripts/theme/apply-window-opacity.sh"

    Timer {
        id: opacitySyncDebounce
        interval: 250
        repeat: false
        onTriggered: root.syncWindowOpacity()
    }

    Process {
        id: opacitySyncProc
        running: false
        stdout: SplitParser {
            onRead: line => console.log("[GeneralConfig - opacitySync]", line)
        }
        stderr: SplitParser {
            onRead: line => console.warn("[GeneralConfig - opacitySync err]", line)
        }
    }

    function syncWindowOpacity() {
        opacitySyncProc.command = [
            "/bin/bash",
            root.applyWindowOpacityScript,
            String(root.panelOpacity)
        ]
        opacitySyncProc.running = false
        opacitySyncProc.running = true
    }

    function postApply(raw) {
        opacitySyncDebounce.restart()
    }

    onPanelOpacityChanged: {
        opacitySyncDebounce.restart()
    }

    // Carpeta de capturas por defecto, localizada según el idioma del shell (fallback: inglés).
    function localizedScreenshotDir() {
        return "$XDG_PICTURES_DIR/" + I18n.t("config.general.default_screenshot_folder", "Screenshots")
    }

    property bool initialDirPending: false
    readonly property bool _i18nReady: I18n._aConfig && Object.keys(I18n._aConfig).length > 0

    function onInitialConfigCreated() {
        initialDirPending = true
        applyLocalizedDir()
    }

    function applyLocalizedDir() {
        if (!initialDirPending || !_i18nReady) return
        initialDirPending = false
        var d = localizedScreenshotDir()
        if (screenshotDir !== d) screenshotDir = d
    }

    on_I18nReadyChanged: applyLocalizedDir()

    function resetSection(moduleId) {
        for (var i = 0; i < schema.length; i++) {
            var f = schema[i]
            if (f.key && f.default !== undefined && root[f.key] !== f.default)
                root[f.key] = f.default
        }
    }

    ConfigBinder { target: root; configName: "general" }

    Component.onDestruction: {
        if (writeSideConfProc.running) writeSideConfProc.running = false
        if (opacitySyncProc.running)   opacitySyncProc.running   = false
    }
}
