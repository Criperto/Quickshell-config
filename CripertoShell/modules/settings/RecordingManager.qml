// RecordingManager.qml — Ventana de configuración de Grabación de pantalla.

import "."

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Services.Pipewire
import CripertoShell 1.0

Item {
    id: root

    readonly property string effRecorderNormal: RecordingConfig.recorderNormal === "auto"
        ? (RecordingState.detectedProfile.recorderNormal || "wf-recorder") : RecordingConfig.recorderNormal
    readonly property string effRecorderHd: RecordingConfig.recorderHd === "auto"
        ? (RecordingState.detectedProfile.recorderHd || "wf-recorder") : RecordingConfig.recorderHd

    // Sinks model
    property var sinkOptions: {
        var list = [];
        var nodes = Pipewire.nodes.values;
        for (var i = 0; i < nodes.length; i++) {
            var n = nodes[i];
            if (n.properties && n.properties["media.class"] === "Audio/Sink") {
                list.push({ value: n.name, label: n.description || n.name });
            }
        }
        return list;
    }

    // Sources model
    property var sourceOptions: {
        var list = [];
        var nodes = Pipewire.nodes.values;
        for (var i = 0; i < nodes.length; i++) {
            var n = nodes[i];
            if (n.properties && n.properties["media.class"] === "Audio/Source") {
                list.push({ value: n.name, label: n.description || n.name });
            }
        }
        return list;
    }

    // Main UI Layout
    Flickable {
        anchors.fill: parent
        contentHeight: mainCol.implicitHeight + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ScrollBar.vertical: CustomScrollBar { id: vbar }

        ColumnLayout {
            id: mainCol
            x: 10
            width: parent.width - 20 - vbar.reservedSpace
            spacing: 14

            // Header
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 6
                spacing: 4

                Text {
                    text: I18n.t("config.recording.title")
                    color: Theme.text
                    font { pixelSize: 22; bold: true; family: Theme.fontFamilyDisplay }
                }
                Text {
                    text: I18n.t("config.recording.subtitle")
                    color: Theme.muted
                    font { pixelSize: 11; family: Theme.fontFamily }
                }
            }

            // General preferences section
            SettingsHeader { title: I18n.t("config.schema.header_general", "General") }

            SettingsRow {
                title: I18n.t("config.recording.high_quality")
                comment: I18n.t("config.recording.high_quality_comment")
                SettingsSwitch {
                    checked: RecordingConfig.highQuality
                    onToggled: RecordingConfig.highQuality = !RecordingConfig.highQuality
                }
            }

            SettingsRow {
                title: I18n.t("config.recording.no_audio")
                comment: I18n.t("config.recording.no_audio_comment")
                SettingsSwitch {
                    checked: RecordingConfig.noAudio
                    onToggled: RecordingConfig.noAudio = !RecordingConfig.noAudio
                }
            }

            SettingsRow {
                title: I18n.t("config.recording.use_mic")
                comment: I18n.t("config.recording.use_mic_comment")
                SettingsSwitch {
                    checked: RecordingConfig.useMic
                    onToggled: RecordingConfig.useMic = !RecordingConfig.useMic
                }
            }

            SettingsRow {
                title: I18n.t("config.recording.show_notification")
                comment: I18n.t("config.recording.show_notification_comment")
                SettingsSwitch {
                    checked: RecordingConfig.showNotification
                    onToggled: RecordingConfig.showNotification = !RecordingConfig.showNotification
                }
            }

            SettingsRow {
                title: I18n.t("config.recording.copy_path")
                comment: I18n.t("config.recording.copy_path_comment")
                SettingsSwitch {
                    checked: RecordingConfig.copyPath
                    onToggled: RecordingConfig.copyPath = !RecordingConfig.copyPath
                }
            }

            PathPickerField {
                title: I18n.t("config.recording.output_dir")
                comment: I18n.t("config.recording.output_dir_comment")
                value: RecordingConfig.outputDir
                placeholder: RecordingConfig.localizedOutputDir()
                isDirectory: true
                multiPath: false
                pickerTitle: I18n.t("config.recording.output_dir")
                contextMenu: sharedContextMenu
                onValChanged: newVal => RecordingConfig.outputDir = newVal
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: I18n.t("config.recording.recorder_normal")
                        color: Theme.text
                        font { pixelSize: 13; family: Theme.fontFamily }
                    }
                    Text {
                        visible: text !== ""
                        text: I18n.t("config.recording.recorder_normal_comment")
                        color: Theme.muted
                        Layout.fillWidth: true
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }

                SettingsSegmentedPicker {
                    currentValue: RecordingConfig.recorderNormal
                    supportedList: {
                        var list = ["auto"];
                        if (RecordingState.hasWfRecorder) list.push("wf-recorder");
                        if (RecordingState.hasGpuScreenRecorder) list.push("gpu-screen-recorder");
                        return list.length > 0 ? list : ["wf-recorder"];
                    }
                    options: [
                        { value: "auto", label: I18n.t("config.recording.codec_auto", "Auto") },
                        { value: "wf-recorder", label: "wf-recorder" },
                        { value: "gpu-screen-recorder", label: "gpu-screen-recorder" }
                    ]
                    onSelected: val => {
                        RecordingConfig.recorderNormal = val;
                        RecordingConfig.videoCodecNormal = "auto";
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: I18n.t("config.recording.recorder_hd")
                        color: Theme.text
                        font { pixelSize: 13; family: Theme.fontFamily }
                    }
                    Text {
                        visible: text !== ""
                        text: I18n.t("config.recording.recorder_hd_comment")
                        color: Theme.muted
                        Layout.fillWidth: true
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }

                SettingsSegmentedPicker {
                    currentValue: RecordingConfig.recorderHd
                    supportedList: {
                        var list = ["auto"];
                        if (RecordingState.hasWfRecorder) list.push("wf-recorder");
                        if (RecordingState.hasGpuScreenRecorder) list.push("gpu-screen-recorder");
                        return list.length > 0 ? list : ["wf-recorder"];
                    }
                    options: [
                        { value: "auto", label: I18n.t("config.recording.codec_auto", "Auto") },
                        { value: "wf-recorder", label: "wf-recorder" },
                        { value: "gpu-screen-recorder", label: "gpu-screen-recorder" }
                    ]
                    onSelected: val => {
                        RecordingConfig.recorderHd = val;
                        RecordingConfig.videoCodecHd = "auto";
                    }
                }
            }

            // Codecs section
            SettingsHeader { title: I18n.t("config.recording.codecs_section") }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: I18n.t("config.recording.codec_normal")
                        color: Theme.text
                        font { pixelSize: 13; family: Theme.fontFamily }
                    }
                    Text {
                        visible: text !== ""
                        text: I18n.t("config.recording.codec_normal_comment")
                        color: Theme.muted
                        Layout.fillWidth: true
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }

                SettingsSegmentedPicker {
                    currentValue: RecordingConfig.codecNormal
                    options: [
                        { value: "aac", label: "AAC" },
                        { value: "mp3", label: "MP3" },
                        { value: "ac3", label: "AC3" },
                        { value: "flac", label: "FLAC" }
                    ]
                    onSelected: val => RecordingConfig.codecNormal = val
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: I18n.t("config.recording.codec_hd")
                        color: Theme.text
                        font { pixelSize: 13; family: Theme.fontFamily }
                    }
                    Text {
                        visible: text !== ""
                        text: I18n.t("config.recording.codec_hd_comment")
                        color: Theme.muted
                        Layout.fillWidth: true
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }

                SettingsSegmentedPicker {
                    currentValue: RecordingConfig.codecHd
                    options: [
                        { value: "libopus", label: "Opus (libopus)" },
                        { value: "opus", label: "Opus" },
                        { value: "flac", label: "FLAC" },
                        { value: "aac", label: "AAC" }
                    ]
                    onSelected: val => RecordingConfig.codecHd = val
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: I18n.t("config.recording.video_codec_normal")
                        color: Theme.text
                        font { pixelSize: 13; family: Theme.fontFamily }
                    }
                    Text {
                        visible: text !== ""
                        text: I18n.t("config.recording.video_codec_normal_comment")
                        color: Theme.muted
                        Layout.fillWidth: true
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }

                SettingsSegmentedPicker {
                    currentValue: RecordingConfig.videoCodecNormal
                    supportedList: root.effRecorderNormal === "gpu-screen-recorder"
                        ? RecordingState.supportedGsrCodecs
                        : RecordingState.supportedVideoCodecs
                    options: root.effRecorderNormal === "gpu-screen-recorder"
                        ? [
                            { value: "auto", label: I18n.t("config.recording.codec_auto", "Auto") },
                            { value: "h264", label: "H.264" },
                            { value: "hevc", label: "HEVC" },
                            { value: "av1", label: "AV1" },
                            { value: "h264_nvidia", label: "H.264 (NVIDIA)" },
                            { value: "hevc_nvidia", label: "HEVC (NVIDIA)" },
                            { value: "av1_nvidia", label: "AV1 (NVIDIA)" },
                            { value: "h264_vulkan", label: "H.264 (Vulkan)" },
                            { value: "hevc_vulkan", label: "HEVC (Vulkan)" },
                            { value: "av1_vulkan", label: "AV1 (Vulkan)" },
                            { value: "vp8", label: "VP8" },
                            { value: "vp9", label: "VP9" },
                            { value: "hevc_hdr", label: "HEVC HDR" },
                            { value: "av1_hdr", label: "AV1 HDR" },
                            { value: "hevc_10bit", label: "HEVC 10bit" },
                            { value: "av1_10bit", label: "AV1 10bit" }
                        ]
                        : [
                            { value: "auto", label: I18n.t("config.recording.codec_auto", "Auto") },
                            { value: "h264_vaapi", label: "H.264 (VA-API)" },
                            { value: "hevc_vaapi", label: "HEVC (VA-API)" },
                            { value: "av1_vaapi", label: "AV1 (VA-API)" },
                            { value: "libx264", label: "x264 (CPU)" },
                            { value: "libx265", label: "x265 (CPU)" }
                        ]
                    onSelected: val => RecordingConfig.videoCodecNormal = val
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: I18n.t("config.recording.video_codec_hd")
                        color: Theme.text
                        font { pixelSize: 13; family: Theme.fontFamily }
                    }
                    Text {
                        visible: text !== ""
                        text: I18n.t("config.recording.video_codec_hd_comment")
                        color: Theme.muted
                        Layout.fillWidth: true
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }

                SettingsSegmentedPicker {
                    currentValue: RecordingConfig.videoCodecHd
                    supportedList: root.effRecorderHd === "gpu-screen-recorder"
                        ? RecordingState.supportedGsrCodecs
                        : RecordingState.supportedVideoCodecs
                    options: root.effRecorderHd === "gpu-screen-recorder"
                        ? [
                            { value: "auto", label: I18n.t("config.recording.codec_auto", "Auto") },
                            { value: "h264", label: "H.264" },
                            { value: "hevc", label: "HEVC" },
                            { value: "av1", label: "AV1" },
                            { value: "h264_nvidia", label: "H.264 (NVIDIA)" },
                            { value: "hevc_nvidia", label: "HEVC (NVIDIA)" },
                            { value: "av1_nvidia", label: "AV1 (NVIDIA)" },
                            { value: "h264_vulkan", label: "H.264 (Vulkan)" },
                            { value: "hevc_vulkan", label: "HEVC (Vulkan)" },
                            { value: "av1_vulkan", label: "AV1 (Vulkan)" },
                            { value: "vp8", label: "VP8" },
                            { value: "vp9", label: "VP9" },
                            { value: "hevc_hdr", label: "HEVC HDR" },
                            { value: "av1_hdr", label: "AV1 HDR" },
                            { value: "hevc_10bit", label: "HEVC 10bit" },
                            { value: "av1_10bit", label: "AV1 10bit" }
                        ]
                        : [
                            { value: "auto", label: I18n.t("config.recording.codec_auto", "Auto") },
                            { value: "h264_vaapi", label: "H.264 (VA-API)" },
                            { value: "hevc_vaapi", label: "HEVC (VA-API)" },
                            { value: "av1_vaapi", label: "AV1 (VA-API)" },
                            { value: "libx264", label: "x264 (CPU)" },
                            { value: "libx265", label: "x265 (CPU)" }
                        ]
                    onSelected: val => RecordingConfig.videoCodecHd = val
                }
            }

            SettingsSpinBox {
                title: I18n.t("config.recording.video_bitrate_hd")
                comment: I18n.t("config.recording.video_bitrate_hd_comment")
                value: RecordingConfig.videoBitrateHd
                minVal: 0
                maxVal: 100
                stepVal: 5
                suffix: " Mbps"
                zeroText: I18n.t("config.recording.automatic", "Automático")
                contextMenu: sharedContextMenu
                onValChanged: val => RecordingConfig.videoBitrateHd = val
            }

            // Fps section
            SettingsHeader { title: I18n.t("config.recording.fps_section") }

            SettingsRow {
                title: I18n.t("config.recording.fps_auto")
                comment: I18n.t("config.recording.fps_auto_comment")
                SettingsSwitch {
                    checked: RecordingConfig.fpsAuto
                    onToggled: RecordingConfig.fpsAuto = !RecordingConfig.fpsAuto
                }
            }

            SettingsSlider {
                title: I18n.t("config.recording.fps_value")
                comment: I18n.t("config.recording.fps_value_comment")
                value: RecordingConfig.fpsValue
                minVal: 10
                maxVal: RecordingState.monitorFps
                active: !RecordingConfig.fpsAuto
                suffix: " FPS"
                snapValues: [60, 120, 144, 165, 240]
                onMoved: val => RecordingConfig.fpsValue = Math.round(val)
            }

            // Audio devices section
            SettingsHeader { title: I18n.t("config.recording.audio_devices_section") }

            SettingsComboBox {
                title: I18n.t("config.recording.audio_sink")
                comment: I18n.t("config.recording.audio_sink_comment")
                currentValue: RecordingConfig.audioSink
                options: [{ value: "default", label: I18n.t("config.recording.default_device") }].concat(root.sinkOptions || [])
                onSelected: val => RecordingConfig.audioSink = String(val)
            }

            SettingsComboBox {
                title: I18n.t("config.recording.audio_source")
                comment: I18n.t("config.recording.audio_source_comment")
                currentValue: RecordingConfig.audioSource
                options: [{ value: "default", label: I18n.t("config.recording.default_device") }].concat(root.sourceOptions || [])
                onSelected: val => RecordingConfig.audioSource = String(val)
            }

            // Footer: Restaurar defaults
            Item { Layout.fillWidth: true; height: 16 }

            RowLayout {
                Layout.fillWidth: true
                Layout.bottomMargin: 10

                SettingsActionButton {
                    id: autoDetectBtn
                    text: I18n.t("config.recording.autodetect_btn", "Auto-detect system")
                    btnColor: Theme.accent
                    implicitHeight: 32
                    fontSize: Theme.fontSizeBody
                    onClicked: RecordingState.autoDetect(true)
                }

                Item { Layout.fillWidth: true } // spacer

                SettingsActionButton {
                    id: restoreBtn
                    text: I18n.t("config.schema.restore_defaults", "Restaurar valores por defecto")
                    btnColor: Theme.warning
                    implicitHeight: 32
                    fontSize: Theme.fontSizeBody
                    onClicked: ConfigRegistry.resetModule("recording")
                }
            }
        }
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
