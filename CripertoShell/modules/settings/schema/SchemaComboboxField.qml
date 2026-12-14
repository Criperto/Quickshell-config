import QtQuick
import CripertoShell 1.0

SettingsComboBox {
    id: cbf

    property var entry
    property string moduleId: ""
    property string labelText: ""

    readonly property var val: {
        if (!cbf.entry) return "";
        var v = ConfigRegistry.getValue(cbf.moduleId, cbf.entry.key);
        return v === undefined ? (cbf.entry.default ?? "") : v;
    }
    readonly property bool isDisabled: {
        if (!cbf.entry || !cbf.entry.disabledWhen) return false;
        var dw = cbf.entry.disabledWhen;
        return ConfigRegistry.getValue(cbf.moduleId, dw.key) === dw.equals;
    }

    width: parent ? parent.width : implicitWidth
    title: cbf.labelText
    comment: cbf.entry ? (cbf.entry.help || cbf.entry.comment || "") : ""
    values: cbf.entry ? (cbf.entry.values || []) : []
    labels: cbf.entry ? (cbf.entry.labels || []) : []
    currentValue: cbf.val
    active: !cbf.isDisabled
    onSelected: val => {
        if (cbf.entry && !cbf.isDisabled) ConfigRegistry.setValue(cbf.moduleId, cbf.entry.key, val);
    }
}
