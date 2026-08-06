pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0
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
          comment: I18n.t("config.anime.disable_notifications_comment") },
        { key: "sfwDir", type: "directory",
          default: "$XDG_PICTURES_DIR/anime/SFW",
          label: I18n.t("config.anime.sfw_dir"),
          comment: I18n.t("config.anime.sfw_dir_comment") },
        { key: "nsfwDir", type: "directory",
          default: "$XDG_PICTURES_DIR/anime/NSFW",
          label: I18n.t("config.anime.nsfw_dir"),
          comment: I18n.t("config.anime.nsfw_dir_comment") }
    ]

    property string animeWindowMode: "window"
    property bool   disableNotifications: false
    property string sfwDir: "$XDG_PICTURES_DIR/anime/SFW"
    property string nsfwDir: "$XDG_PICTURES_DIR/anime/NSFW"

    ConfigBinder { target: root; configName: "anime" }
}
