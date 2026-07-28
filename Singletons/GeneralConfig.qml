// GeneralConfig.qml — singleton de configuración general de la interfaz de Quickshell.
//
// Lee ~/.config/quickshell/config/general.conf vía ConfigBinder.
// Si el archivo no existe se crea con defaults. watchChanges → reload live.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."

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
        { key: "hideScrollbars", type: "bool", default: false,
          label: I18n.t("config.general.hide_scrollbars"),
          comment: I18n.t("config.general.hide_scrollbars_comment") },
        { key: "showScrollIndicators", type: "bool", default: false,
          label: I18n.t("config.general.show_scroll_indicators"),
          comment: I18n.t("config.general.show_scroll_indicators_comment") }
    ]

    // ── Properties tunables ──────────────────────────────────────────────
    property int panelOpacity: 80
    property int osdOpacity: 75
    property bool hideScrollbars: false
    property bool showScrollIndicators: false

    ConfigBinder { target: root; configName: "general" }
}
