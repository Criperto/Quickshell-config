// GeneralConfig.qml — singleton de configuración general de la interfaz de Quickshell.
//
// Lee ~/.config/quickshell/config/general.conf vía ConfigBinder.
// Si el archivo no existe se crea con defaults. watchChanges → reload live.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0
Singleton {
    id: root

    // ── Schema declarativo ───────────────────────────────────────────────
    readonly property var schema: [
        { header: I18n.t("config.general.header_appearance"),
          key: "panelOpacity", type: "int", min: 0, max: 100, default: 80,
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
        { key: "hideScrollbars", type: "bool", default: false,
          label: I18n.t("config.general.hide_scrollbars"),
          comment: I18n.t("config.general.hide_scrollbars_comment") },
        { key: "iconRadius", type: "int", min: 0, max: 100, default: 45,
          label: I18n.t("config.general.icon_radius"),
          comment: I18n.t("config.general.icon_radius_comment") },
        { key: "classicThisPc", type: "bool", default: false,
          label: I18n.t("config.general.classic_thispc"),
          comment: I18n.t("config.general.classic_thispc_comment") },
        { header: I18n.t("config.general.header_privacy"),
          key: "privacyAuditEnabled", type: "bool", default: true,
          label: I18n.t("config.general.privacy_audit_enabled"),
          comment: I18n.t("config.general.privacy_audit_enabled_comment") },
    ]

    // ── Properties tunables ──────────────────────────────────────────────
    property int panelOpacity: 80
    property int osdOpacity: 75
    property int osdRadius: -1
    property int osdEdgeGap: -1
    property int appletOpacity: 75
    property bool hideScrollbars: false
    property int iconRadius: 45
    property bool classicThisPc: false
    property bool privacyAuditEnabled: true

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

    ConfigBinder { target: root; configName: "general" }
}
