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

    width: parent ? parent.width : implicitWidth
    title: cbf.labelText
    comment: cbf.entry ? (cbf.entry.help || cbf.entry.comment || "") : ""
    values: cbf.entry ? (cbf.entry.values || []) : []
    labels: cbf.entry ? (cbf.entry.labels || []) : []
    currentValue: cbf.val
    onSelected: val => {
        if (cbf.entry) ConfigRegistry.setValue(cbf.moduleId, cbf.entry.key, val);
    }
}
