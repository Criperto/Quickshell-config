import QtQuick
import CripertoShell 1.0

SettingsSpinBox {
    id: nsf

    property var entry
    property string moduleId: ""
    property string labelText: ""

    readonly property real currentVal: {
        if (!nsf.entry) return 0;
        var v = ConfigRegistry.getValue(nsf.moduleId, nsf.entry.key);
        return v === undefined ? (nsf.entry.default ?? 0) : v;
    }
    readonly property bool isDisabled: {
        if (!nsf.entry || !nsf.entry.disabledWhen) return false;
        var dw = nsf.entry.disabledWhen;
        return ConfigRegistry.getValue(nsf.moduleId, dw.key) === dw.equals;
    }

    width: parent ? parent.width : implicitWidth
    title: nsf.labelText
    comment: nsf.entry ? (nsf.entry.help || nsf.entry.comment || "") : ""
    value: nsf.currentVal
    isInt: !!(nsf.entry && nsf.entry.type === "int")
    decimals: (nsf.entry && nsf.entry.decimals !== undefined) ? nsf.entry.decimals : (isInt ? 0 : 2)
    minVal: (nsf.entry && nsf.entry.min !== undefined) ? nsf.entry.min : (isInt ? -2147483647 : -1e12)
    maxVal: (nsf.entry && nsf.entry.max !== undefined) ? nsf.entry.max : (isInt ? 2147483647 : 1e12)
    stepVal: (nsf.entry && nsf.entry.step !== undefined) ? nsf.entry.step : 1
    suffix: nsf.entry ? (nsf.entry.suffix || "") : ""
    active: !nsf.isDisabled
    onValChanged: newVal => {
        if (nsf.entry && !nsf.isDisabled)
            ConfigRegistry.setValue(nsf.moduleId, nsf.entry.key, newVal);
    }
}
