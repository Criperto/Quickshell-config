// NotifOsdConfig.qml — singleton de configuración del NotificationOsd.
//
// Lee ~/.config/quickshell/config/notifosd.conf vía ConfigIO.parseIni.
// Si el archivo no existe se crea con defaults. watchChanges → reload live.
//
// El schema declara tipos, rangos, labels y comentarios → fuente única
// para la Config App (Singletons/ConfigRegistry.qml) y para serializar el
// .conf con cabeceras consistentes.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0
Singleton {
    id: root

    // ── Schema declarativo ───────────────────────────────────────────────
    readonly property var schema: [
        { key: "maxVisible",      type: "int", min: 1,   max: 20,    default: 10,
          label: I18n.t("config.notifosd.max_visible"),
          comment: I18n.t("config.notifosd.max_visible_comment") },
        { key: "listWidth",       type: "int", min: 100, max: 1200,  default: 450,
          label: I18n.t("config.notifosd.list_width"),
          comment: I18n.t("config.notifosd.list_width_comment") },
        { key: "pillSpacing",     type: "int", min: 0,   max: 40,    default: 4,
          label: I18n.t("config.notifosd.pill_spacing"),
          comment: I18n.t("config.notifosd.pill_spacing_comment") },
        { key: "minPillWidth",    type: "int", min: 100, max: 800,   default: 220,
          label: I18n.t("config.notifosd.min_pill_width"),
          comment: I18n.t("config.notifosd.min_pill_width_comment") },
        { key: "pillPadding",     type: "int", min: 0,   max: 80,    default: 30,
          label: I18n.t("config.notifosd.pill_padding"),
          comment: I18n.t("config.notifosd.pill_padding_comment") },
        { key: "pillHeight",      type: "int", min: 16,  max: 80,    default: 31,
          label: I18n.t("config.notifosd.pill_height"),
          comment: I18n.t("config.notifosd.pill_height_comment") },
        { key: "defaultExpireMs", type: "int", min: 100, max: 600000, default: 7000,
          widget: "spinbox", step: 500, suffix: " ms",
          label: I18n.t("config.notifosd.default_expire"),
          comment: I18n.t("config.notifosd.default_expire_comment") },
        { header: I18n.t("config.notifosd.header_auto_dnd"),
          key: "autoDndEnabled", type: "bool", default: true,
          label: I18n.t("config.notifosd.auto_dnd"),
          comment: I18n.t("config.notifosd.auto_dnd_comment") },
        { key: "dndWhileRecording", type: "bool", default: false,
          label: I18n.t("config.notifosd.dnd_while_recording"),
          comment: I18n.t("config.notifosd.dnd_while_recording_comment") },
        { header: I18n.t("config.notifosd.header_multimonitor"),
          key: "monitorMode", type: "enum",
          default: "focused",
          values: ["focused", "all", "primary"],
          labels: [
              I18n.t("config.notifosd.monitor_mode_focused"),
              I18n.t("config.notifosd.monitor_mode_all"),
              I18n.t("config.notifosd.monitor_mode_primary")
          ],
          label: I18n.t("config.notifosd.monitor_mode"),
          comment: I18n.t("config.notifosd.monitor_mode_comment") },
    ]

    // ── Properties tunables (consumers bindean acá) ─────────────────────
    property int maxVisible:      10
    property int listWidth:       450
    property int pillSpacing:     4
    property int minPillWidth:    220
    property int pillPadding:     30
    property int pillHeight:      31
    property int  defaultExpireMs: 7000
    property bool autoDndEnabled:  true
    property bool dndWhileRecording: false
    property string monitorMode:  "focused"

    ConfigBinder { target: root; configName: "notifosd" }
}
