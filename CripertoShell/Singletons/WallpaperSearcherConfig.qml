pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0
Singleton {
    id: root

    readonly property var schema: [
        { key: "disableNotifications", type: "bool",
          default: false,
          label: I18n.t("config.wallpaper_searcher.disable_notifications"),
          comment: I18n.t("config.wallpaper_searcher.disable_notifications_comment") },
        { key: "sfwDir", type: "directory",
          default: "$XDG_PICTURES_DIR/Wallpapers/SFW",
          label: I18n.t("config.wallpaper_searcher.sfw_dir"),
          comment: I18n.t("config.wallpaper_searcher.sfw_dir_comment") },
        { key: "nsfwDir", type: "directory",
          default: "$XDG_PICTURES_DIR/Wallpapers/NSFW",
          label: I18n.t("config.wallpaper_searcher.nsfw_dir"),
          comment: I18n.t("config.wallpaper_searcher.nsfw_dir_comment") },
        { key: "cacheMaxMb", type: "int", min: 10, max: 500, step: 5, default: 50,
          label: I18n.t("config.wallpaper_searcher.cache_max_mb"),
          comment: I18n.t("config.wallpaper_searcher.cache_max_mb_comment") }
    ]

    property bool   disableNotifications: false
    property string sfwDir: "$XDG_PICTURES_DIR/Wallpapers/SFW"
    property string nsfwDir: "$XDG_PICTURES_DIR/Wallpapers/NSFW"
    property int    cacheMaxMb: 50

    ConfigBinder { target: root; configName: "wallpaper_searcher" }
}
