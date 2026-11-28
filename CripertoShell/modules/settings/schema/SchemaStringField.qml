import QtQuick
import CripertoShell 1.0

SettingsTextField {
    id: sf

    property var entry
    property string moduleId: ""
    property string labelText: ""

    readonly property string val: {
        if (!sf.entry) return "";
        var v = ConfigRegistry.getValue(sf.moduleId, sf.entry.key);
        return v === undefined ? (sf.entry.default ?? "") : v;
    }
    readonly property bool isDisabled: {
        if (!sf.entry || !sf.entry.disabledWhen) return false;
        var dw = sf.entry.disabledWhen;
        return ConfigRegistry.getValue(sf.moduleId, dw.key) === dw.equals;
    }

    width: parent ? parent.width : implicitWidth
    title: sf.labelText
    comment: sf.entry ? (sf.entry.help || "") : ""
    value: sf.val
    active: !sf.isDisabled
    onCommitted: newVal => {
        if (sf.entry && !sf.isDisabled)
            ConfigRegistry.setValue(sf.moduleId, sf.entry.key, newVal);
    }
}
