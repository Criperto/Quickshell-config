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

    component DeviceSelector: ColumnLayout {
        id: ds
        property string title: ""
        property string comment: ""
        property string currentValue: "default"
        property var model: []
        property bool menuOpen: false
        signal selected(string value)

        spacing: 4
        Layout.fillWidth: true

        function getLabel(val) {
            if (val === "default") return I18n.t("config.recording.default_device")
            for (var i = 0; i < model.length; i++) {
                if (model[i].value === val) return model[i].label
            }
            return val
        }

        Text {
            text: ds.title
            color: Theme.text
            font { pixelSize: 11; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.8 }
        }

        Rectangle {
            id: btn
            Layout.fillWidth: true
            Layout.preferredHeight: 38
            radius: 8
            color: hov.hovered
                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
            border.width: 1
            Behavior on color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 100 } }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12; anchors.rightMargin: 12
                Text {
                    Layout.fillWidth: true
                    text: ds.getLabel(ds.currentValue)
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: 13 }
                    elide: Text.ElideRight
                }
                Image {
                    width: 14; height: 14
                    sourceSize: Qt.size(14, 14)
                    source: Theme.iconsPath + "chevron-down.svg"
                    rotation: ds.menuOpen ? 180 : 0
                    Behavior on rotation { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; NumberAnimation { duration: 150; easing.type: Easing.InOutQuad } }                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                }
            }
            HoverHandler { id: hov }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    ds.menuOpen = !ds.menuOpen
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            clip: true
            Layout.preferredHeight: ds.menuOpen ? Math.min(180, dropInner.implicitHeight) : 0
            Behavior on Layout.preferredHeight { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }            radius: 8
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.05), 1)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
            border.width: ds.menuOpen ? 1 : 0

            Flickable {
                anchors.fill: parent
                clip: true
                contentHeight: dropInner.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: CustomScrollBar { id: dropSb; thickness: 6; alwaysOn: true; thumbOpacity: 0.6 }

                ColumnLayout {
                    id: dropInner
                    x: 10
                    width: parent.width - 16 - dropSb.reservedSpace
                    spacing: 0

                    Item {
                        Layout.preferredHeight: 34
                        Layout.fillWidth: true

                        // GTK4 Adwaita-style hover: accent pill con margen horizontal y borde
                        Rectangle {
                            anchors {
                                fill: parent
                                leftMargin: 4
                                rightMargin: 4
                                topMargin: 2
                                bottomMargin: 2
                            }
                            radius: 6
                            color: itemMA.containsMouse
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
                                : "transparent"
                            border.color: itemMA.containsMouse
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
                                : "transparent"
                            border.width: 1

                            Behavior on color {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                ColorAnimation { duration: 80 }
                            }
                            Behavior on border.color {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                ColorAnimation { duration: 80 }
                            }
                        }

                        Text {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            verticalAlignment: Text.AlignVCenter
                            text: I18n.t("config.recording.default_device")
                            color: itemMA.containsMouse ? Theme.accent : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 13 }
                        }

                        Rectangle {
                            anchors.right: parent.right
                            anchors.rightMargin: 16
                            anchors.verticalCenter: parent.verticalCenter
                            width: 8; height: 8
                            radius: 4
                            color: Theme.accent
                            visible: ds.currentValue === "default"
                        }

                        MouseArea {
                            id: itemMA
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                ds.selected("default")
                                ds.menuOpen = false
                            }
                        }
                    }

                    Repeater {
                        model: ds.model
                        delegate: Item {
                            Layout.preferredHeight: 34
                            Layout.fillWidth: true

                            // GTK4 Adwaita-style hover: accent pill con margen horizontal y borde
                            Rectangle {
                                anchors {
                                    fill: parent
                                    leftMargin: 4
                                    rightMargin: 4
                                    topMargin: 2
                                    bottomMargin: 2
                                }
                                radius: 6
                                color: itemMA2.containsMouse
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
                                    : "transparent"
                                border.color: itemMA2.containsMouse
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
                                    : "transparent"
                                border.width: 1

                                Behavior on color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 80 }
                                }
                                Behavior on border.color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 80 }
                                }
                            }

                            Text {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                verticalAlignment: Text.AlignVCenter
                                text: modelData.label
                                color: itemMA2.containsMouse ? Theme.accent : Theme.text
                                font { family: Theme.fontFamily; pixelSize: 13 }
                                elide: Text.ElideRight
                            }

                            Rectangle {
                                anchors.right: parent.right
                                anchors.rightMargin: 16
                                anchors.verticalCenter: parent.verticalCenter
                                width: 8; height: 8
                                radius: 4
                                color: Theme.accent
                                visible: ds.currentValue === modelData.value
                            }

                            MouseArea {
                                id: itemMA2
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    ds.selected(modelData.value)
                                    ds.menuOpen = false
                                }
                            }
                        }
                    }
                }
            }
        }

        Text {
            visible: ds.comment !== ""
            text: ds.comment
            color: Theme.muted
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            font { pixelSize: 11; family: Theme.fontFamily }
        }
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
                placeholder: "$XDG_VIDEOS_DIR/screenrecord"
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
                        var list = [];
                        if (RecordingState.hasWfRecorder) list.push("wf-recorder");
                        if (RecordingState.hasGpuScreenRecorder) list.push("gpu-screen-recorder");
                        return list.length > 0 ? list : ["wf-recorder"];
                    }
                    options: [
                        { value: "wf-recorder", label: "wf-recorder" },
                        { value: "gpu-screen-recorder", label: "gpu-screen-recorder" }
                    ]
                    onSelected: val => {
                        RecordingConfig.recorderNormal = val;
                        if (val === "gpu-screen-recorder") {
                            RecordingConfig.videoCodecNormal = "auto";
                        } else {
                            RecordingConfig.videoCodecNormal = "h264_vaapi";
                        }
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
                        var list = [];
                        if (RecordingState.hasWfRecorder) list.push("wf-recorder");
                        if (RecordingState.hasGpuScreenRecorder) list.push("gpu-screen-recorder");
                        return list.length > 0 ? list : ["wf-recorder"];
                    }
                    options: [
                        { value: "wf-recorder", label: "wf-recorder" },
                        { value: "gpu-screen-recorder", label: "gpu-screen-recorder" }
                    ]
                    onSelected: val => {
                        RecordingConfig.recorderHd = val;
                        if (val === "gpu-screen-recorder") {
                            RecordingConfig.videoCodecHd = "auto";
                        } else {
                            RecordingConfig.videoCodecHd = "h264_vaapi";
                        }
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
                    supportedList: RecordingConfig.recorderNormal === "gpu-screen-recorder"
                        ? RecordingState.supportedGsrCodecs
                        : RecordingState.supportedVideoCodecs
                    options: RecordingConfig.recorderNormal === "gpu-screen-recorder"
                        ? [
                            { value: "auto", label: "Auto" },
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
                    supportedList: RecordingConfig.recorderHd === "gpu-screen-recorder"
                        ? RecordingState.supportedGsrCodecs
                        : RecordingState.supportedVideoCodecs
                    options: RecordingConfig.recorderHd === "gpu-screen-recorder"
                        ? [
                            { value: "auto", label: "Auto" },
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

            DeviceSelector {
                title: I18n.t("config.recording.audio_sink")
                comment: I18n.t("config.recording.audio_sink_comment")
                currentValue: RecordingConfig.audioSink
                model: root.sinkOptions
                onSelected: val => RecordingConfig.audioSink = val
            }

            DeviceSelector {
                title: I18n.t("config.recording.audio_source")
                comment: I18n.t("config.recording.audio_source_comment")
                currentValue: RecordingConfig.audioSource
                model: root.sourceOptions
                onSelected: val => RecordingConfig.audioSource = val
            }

            // Footer: Restaurar defaults
            Item { Layout.fillWidth: true; height: 16 }

            RowLayout {
                Layout.fillWidth: true
                Layout.bottomMargin: 10

                Item { Layout.fillWidth: true } // spacer

                Rectangle {
                    id: restoreBtn
                    implicitWidth: restoreTxt.implicitWidth + 32
                    implicitHeight: 32
                    radius: 8
                    color: restoreMA.pressed
                        ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.22)
                        : restoreHov.containsMouse
                          ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.14)
                          : Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.08)

                    scale: restoreMA.pressed ? 0.94 : 1.0
                    Behavior on color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 80 } }                    Behavior on scale { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                    HoverHandler { id: restoreHov }

                    Text {
                        id: restoreTxt
                        anchors.centerIn: parent
                        text: I18n.t("config.schema.restore_defaults", "Restaurar valores por defecto")
                        color: Theme.warning
                        font { pixelSize: 12; bold: true; family: Theme.fontFamily }
                    }

                    MouseArea {
                        id: restoreMA
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ConfigRegistry.resetModule("recording")
                    }
                }
            }
        }
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
