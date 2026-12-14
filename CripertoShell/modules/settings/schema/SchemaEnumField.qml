import QtQuick
import CripertoShell 1.0

SettingsSegmentedPicker {
    id: ef

    property var entry
    property string moduleId: ""
    property string labelText: ""

    readonly property bool isAutoLocked: ef.moduleId === "wallpaper" && ef.entry && ef.entry.key === "direction" && WallpaperConfig.autoVertical
    readonly property bool isDisabled: {
        if (!ef.entry || !ef.entry.disabledWhen) return false;
        var dw = ef.entry.disabledWhen;
        return ConfigRegistry.getValue(ef.moduleId, dw.key) === dw.equals;
    }
    readonly property var val: {
        if (!ef.entry) return "";
        if (isAutoLocked) return WallpaperConfig.effectiveAxis;
        var v = ConfigRegistry.getValue(ef.moduleId, ef.entry.key);
        return v === undefined ? (ef.entry.default ?? "") : v;
    }

    width: parent ? parent.width : implicitWidth
    title: ef.isAutoLocked ? I18n.t("config.wallpaper.direction_auto", "Dirección automática") : ef.labelText
    comment: ef.entry ? (ef.entry.help || "") : ""
    values: ef.entry ? (ef.entry.values || []) : []
    labels: ef.entry ? (ef.entry.labels || []) : []
    disabledValues: ef.entry ? (ef.entry.disabledValues || []) : []
    currentValue: ef.val
    active: !ef.isDisabled
    locked: ef.isAutoLocked
    onSelectedValue: raw => {
        if (ef.entry && !ef.isDisabled) ConfigRegistry.setValue(ef.moduleId, ef.entry.key, raw);
    }
}
