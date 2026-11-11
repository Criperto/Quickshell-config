// RecordingConfig.qml — Configuración persistente para la grabación de pantalla.
//
// Lee ~/.config/quickshell/config/recording.conf vía ConfigIO.parseIni.
// Si el archivo no existe se crea con defaults. watchChanges → reload live.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0
import CripertoShell 1.0
Singleton {
    id: root

    // ── Schema declarativo ───────────────────────────────────────────────
    readonly property var schema: [
        { key: "highQuality", type: "bool", default: false,
          label: I18n.t("config.recording.high_quality"),
          comment: I18n.t("config.recording.high_quality_comment") },
        { key: "noAudio",     type: "bool", default: false,
          label: I18n.t("config.recording.no_audio"),
          comment: I18n.t("config.recording.no_audio_comment") },
        { key: "useMic",      type: "bool", default: false,
          label: I18n.t("config.recording.use_mic"),
          comment: I18n.t("config.recording.use_mic_comment") },
        { key: "showNotification", type: "bool", default: false,
          label: I18n.t("config.recording.show_notification"),
          comment: I18n.t("config.recording.show_notification_comment") },
        { key: "copyPath",    type: "bool", default: false,
          label: I18n.t("config.recording.copy_path"),
          comment: I18n.t("config.recording.copy_path_comment") },
        { key: "outputDir",   type: "string", default: "",
          label: I18n.t("config.recording.output_dir"),
          comment: I18n.t("config.recording.output_dir_comment") },
        { key: "codecNormal", type: "string", default: "aac",
          label: I18n.t("config.recording.codec_normal"),
          comment: I18n.t("config.recording.codec_normal_comment") },
        { key: "codecHd",     type: "string", default: "libopus",
          label: I18n.t("config.recording.codec_hd"),
          comment: I18n.t("config.recording.codec_hd_comment") },
        { key: "videoCodecNormal", type: "string", default: "h264_vaapi",
          label: I18n.t("config.recording.video_codec_normal"),
          comment: I18n.t("config.recording.video_codec_normal_comment") },
        { key: "videoCodecHd", type: "string", default: "auto",
          label: I18n.t("config.recording.video_codec_hd"),
          comment: I18n.t("config.recording.video_codec_hd_comment") },
        { key: "videoBitrateHd", type: "int", default: 0,
          label: I18n.t("config.recording.video_bitrate_hd"),
          comment: I18n.t("config.recording.video_bitrate_hd_comment") },
        { key: "recorderNormal", type: "string", default: "wf-recorder",
          label: I18n.t("config.recording.recorder_normal"),
          comment: I18n.t("config.recording.recorder_normal_comment") },
        { key: "recorderHd",     type: "string", default: "gpu-screen-recorder",
          label: I18n.t("config.recording.recorder_hd"),
          comment: I18n.t("config.recording.recorder_hd_comment") },
        { key: "fpsAuto",     type: "bool", default: true,
          label: I18n.t("config.recording.fps_auto"),
          comment: I18n.t("config.recording.fps_auto_comment") },
        { key: "fpsValue",    type: "int", default: 60,
          label: I18n.t("config.recording.fps_value"),
          comment: I18n.t("config.recording.fps_value_comment") },
        { key: "audioSink",   type: "string", default: "default",
          label: I18n.t("config.recording.audio_sink"),
          comment: I18n.t("config.recording.audio_sink_comment") },
        { key: "audioSource", type: "string", default: "default",
          label: I18n.t("config.recording.audio_source"),
          comment: I18n.t("config.recording.audio_source_comment") }
    ]

    // ── Properties tunables ──────────────────────────────────────────────
    property bool highQuality: false
    property bool noAudio:     false
    property bool useMic:      false
    property bool showNotification: false
    property bool copyPath:     false
    property string outputDir: ""
    property string codecNormal: "aac"
    property string codecHd: "libopus"
    property string videoCodecNormal: "h264_vaapi"
    property string videoCodecHd: "auto"
    property int videoBitrateHd: 0
    property string recorderNormal: "wf-recorder"
    property string recorderHd: "gpu-screen-recorder"
    property bool fpsAuto: true
    property int fpsValue: 60
    property string audioSink: "default"
    property string audioSource: "default"

    ConfigBinder { target: root; configName: "recording" }
}
