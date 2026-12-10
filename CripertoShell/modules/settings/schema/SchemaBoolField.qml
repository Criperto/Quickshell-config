import QtQuick
import CripertoShell 1.0

SettingsRow {
    id: bf

    property var entry
    property string moduleId: ""
    property string labelText: ""

    readonly property bool val: bf.entry ? ConfigRegistry.getValue(bf.moduleId, bf.entry.key) === true : false
    readonly property bool isDisabled: {
        if (!bf.entry || !bf.entry.disabledWhen) return false;
        var dw = bf.entry.disabledWhen;
        return ConfigRegistry.getValue(bf.moduleId, dw.key) === dw.equals;
    }

    width: parent ? parent.width : implicitWidth
    title: bf.labelText
    comment: bf.entry ? (bf.entry.help || bf.entry.comment || "") : ""
    active: !bf.isDisabled
    bordered: true
    clickable: true
    onClicked: {
        if (bf.entry && !bf.isDisabled)
            ConfigRegistry.setValue(bf.moduleId, bf.entry.key, !bf.val);
    }

    SettingsSwitch {
        checked: bf.val
        enabled: !bf.isDisabled
        externalPressed: bf.pressed
        onToggled: {
            if (bf.entry && !bf.isDisabled)
                ConfigRegistry.setValue(bf.moduleId, bf.entry.key, !bf.val);
        }
    }
}
