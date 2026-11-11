// AudioConfig.qml — singleton de configuración de audio.
//
// Persiste preferencias en ~/.config/quickshell/config/audio.conf.
// Si el archivo no existe se crea con defaults. watchChanges → reload live.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0
Singleton {
    id: root

    // ── Schema declarativo ───────────────────────────────────────────────
    readonly property var schema: [
        { header: I18n.t("config.audio.header_behavior"),
          key: "scrollStep", type: "int", min: 1, max: 20, default: 5,
          label: I18n.t("config.audio.scroll_step"),
          comment: I18n.t("config.audio.scroll_step_comment") },
        { key: "maxAppBoost", type: "real", min: 1.0, max: 2.0, default: 1.0,
          label: I18n.t("config.audio.max_app_boost"),
          comment: I18n.t("config.audio.max_app_boost_comment") },
        { key: "useConfigAppForMixer", type: "bool", default: true,
          label: I18n.t("config.audio.mixer_in_configapp"),
          comment: I18n.t("config.audio.mixer_in_configapp_comment") },
        { key: "unmuteOnVolumeChange", type: "bool", default: true,
          label: I18n.t("config.audio.auto_unmute"),
          comment: I18n.t("config.audio.auto_unmute_comment") },
        { header: I18n.t("config.audio.header_visibility"),
          key: "showAppSliders", type: "bool", default: true,
          label: I18n.t("config.audio.show_app_sliders"),
          comment: I18n.t("config.audio.show_app_sliders_comment") },
        { key: "osdEnabled", type: "bool", default: true,
          label: I18n.t("config.audio.osd_enabled"),
          comment: I18n.t("config.audio.osd_enabled_comment") },
        { key: "osdDuration", type: "int", min: 500, max: 5000, default: 2000,
          widget: "spinbox",
          label: I18n.t("config.audio.osd_duration"),
          comment: I18n.t("config.audio.osd_duration_comment") },
    ]

    // ── Properties tunables ──────────────────────────────────────────────
    property int    scrollStep:           5
    property real   maxAppBoost:          1.0
    property bool   unmuteOnVolumeChange: true
    property bool   showAppSliders:       true
    property bool   osdEnabled:              true
    property int    osdDuration:             2000
    property bool   useConfigAppForMixer:    true

    function clampVolume(vol, maxVol) {
        var maxV = (maxVol !== undefined && maxVol !== null) ? maxVol : 1.0;
        var clamped = Math.max(0.0, Math.min(maxV, vol));
        return Math.round(clamped * 100) / 100;
    }

    ConfigBinder { target: root; configName: "audio" }
}
