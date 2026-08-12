pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0
Singleton {
    id: root

    readonly property var schema: [
        { key: "barStyle", type: "enum",
          default: "bar",
          values: ["pills", "bar", "bar-curved"],
          labels: [I18n.t("bar.style.label_pills"), I18n.t("bar.style.label_bar"), I18n.t("bar.style.label_curved")],
          label: I18n.t("bar.style.title"),
          comment: I18n.t("bar.style.comment") },
        { key: "workspaceLabelStyle", type: "enum",
          default: "numbers",
          values: ["numbers", "roman", "japanese"],
          labels: [I18n.t("bar.workspace_label.label_numbers"), I18n.t("bar.workspace_label.label_roman"), I18n.t("bar.workspace_label.label_japanese")],
          label: I18n.t("bar.workspace_label.title"),
          comment: I18n.t("bar.workspace_label.comment") },
        { key: "hideWorkspaceLabels", type: "bool",
          default: false,
          label: I18n.t("bar.workspace_hide_labels.title"),
          comment: I18n.t("bar.workspace_hide_labels.comment") },
        { key: "autoHide", type: "bool",
          default: false,
          label: I18n.t("bar.autohide.title"),
          comment: I18n.t("bar.autohide.comment") },
        { key: "barPosition", type: "enum",
          default: "top",
          values: ["top", "bottom"],
          labels: [I18n.t("bar.position.label_top"), I18n.t("bar.position.label_bottom")],
          label: I18n.t("bar.position.title"),
          comment: I18n.t("bar.position.comment") },
        { header: I18n.t("bar.header_appearance"),
          key: "bgOpacity", type: "real", min: 0.0, max: 1.0, default: 0.75,
          label: I18n.t("bar.bg_opacity") },
        { key: "barHeight", type: "int", min: 5, max: 50, default: 30,
          label: I18n.t("bar.bar_height"),
          comment: I18n.t("bar.bar_height_comment") },
        { key: "notchSpace", type: "int", min: 0, max: 500, default: 0,
          widget: "spinbox", step: 5, suffix: " px",
          label: I18n.t("bar.notch_space.title"),
          comment: I18n.t("bar.notch_space.comment") },
        { key: "privacyDot", type: "bool",
          default: true,
          label: I18n.t("bar.privacy_dot.title"),
          comment: I18n.t("bar.privacy_dot.comment") },
        { key: "privacyDotAnimation", type: "bool",
          default: true,
          label: I18n.t("bar.privacy_dot_animation.title"),
          comment: I18n.t("bar.privacy_dot_animation.comment") }
    ]

    property string barStyle: "bar"
    property string workspaceLabelStyle: "numbers"
    property bool hideWorkspaceLabels: false
    property bool autoHide: false
    property string barPosition: "top"
    property real bgOpacity: 0.75
    readonly property real appletOpacity: GeneralConfig.appletOpacity / 100.0
    property int barHeight: 30
    property int notchSpace: 0
    property bool privacyDot: true
    property bool privacyDotAnimation: true

    readonly property real effectiveBgOpacity: GamemodeService.gamemodeActive ? 1.0 : bgOpacity
    readonly property real effectiveAppletOpacity: GeneralConfig.effectiveAppletOpacity

    readonly property bool barAtBottom: barPosition === "bottom"
    readonly property int barOffset: autoHide ? barHeight : 0
    readonly property int barTopOffset: barAtBottom ? 0 : barOffset
    readonly property int barBottomOffset: barAtBottom ? barOffset : 0

    readonly property color appletBgColor: Qt.hsva(Theme.surface.hsvHue,
                                                   Math.min(1, Theme.surface.hsvSaturation),
                                                   Math.min(1, Theme.surface.hsvValue + 0.1),
                                                   effectiveAppletOpacity)

    ConfigBinder { target: root; configName: "bar" }
}
