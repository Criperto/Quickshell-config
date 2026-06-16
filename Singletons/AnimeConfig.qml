pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."

Singleton {
    id: root

    readonly property var schema: [
        { key: "animeWindowMode", type: "enum",
          default: "window",
          values: ["window", "panel-left", "panel-right"],
          labels: [I18n.t("config.anime.label_window"), I18n.t("config.anime.label_panel_left"), I18n.t("config.anime.label_panel_right")],
          label: I18n.t("config.anime.title"),
          comment: I18n.t("config.anime.comment") },
        { key: "disableNotifications", type: "bool",
          default: false,
          label: I18n.t("config.anime.disable_notifications"),
          comment: I18n.t("config.anime.disable_notifications_comment") }
    ]

    property string animeWindowMode: "window"
    property bool   disableNotifications: false

    ConfigBinder { target: root; configName: "anime" }
}
