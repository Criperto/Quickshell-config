import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

ColumnLayout {
    id: nf

    property var entry
    property string moduleId: ""
    property string labelText: ""

    readonly property real val: {
        if (!nf.entry) return 0;
        var v = ConfigRegistry.getValue(nf.moduleId, nf.entry.key);
        return v === undefined ? (nf.entry.default ?? 0) : v;
    }
    readonly property real minV: {
        if (!nf.entry) return 0;
        if (nf.entry.dynamicMinKey) {
            var dynVal = ConfigRegistry.getValue(nf.moduleId, nf.entry.dynamicMinKey);
            if (dynVal !== undefined) return dynVal;
        }
        return nf.entry.min !== undefined ? nf.entry.min : 0;
    }
    readonly property real maxV: nf.entry && nf.entry.max !== undefined ? nf.entry.max : 100
    readonly property bool isInt: !!(nf.entry && nf.entry.type === "int")
    readonly property bool isDisabled: {
        if (!nf.entry || !nf.entry.disabledWhen) return false;
        var dw = nf.entry.disabledWhen;
        return ConfigRegistry.getValue(nf.moduleId, dw.key) === dw.equals;
    }

    readonly property string syncDisplayText: {
        if (!nf.entry) return "";
        var currentVal = nf.isInt ? Math.round(nf.val) : nf.val;
        if (currentVal === -1 && nf.entry.syncFrom) {
            var sourceName = nf.entry.syncFrom;
            var resolvedVal = "";
            if (sourceName === "MainPanel") {
                var mainMargin = BarStyleConfig.barStyle === "floating" ? BarStyleConfig.effectiveFloatingMargin : 0;
                resolvedVal = mainMargin + " px";
            } else if (sourceName === "Hyprland") {
                var rawHyprVal = (nf.entry.key === "customMargin" || nf.entry.key === "edgeGap" || nf.entry.key === "osdEdgeGap" || nf.entry.key === "floatingMargin" || nf.entry.key === "islandSpacing")
                    ? HyprlandConfig.gapsOut
                    : HyprlandConfig.rounding;
                var minHyprVal = nf.entry.key === "islandSpacing" ? 4 : 0;
                var clampedHyprVal = (nf.entry.max !== undefined)
                    ? Math.min(nf.entry.max, Math.max(minHyprVal, rawHyprVal))
                    : Math.max(minHyprVal, rawHyprVal);
                resolvedVal = clampedHyprVal + " px";
            }
            return I18n.t("config.schema.syncing_from", "sincronizando valor desde %1").replace("%1", sourceName) + (resolvedVal !== "" ? " (" + resolvedVal + ")" : "");
        }
        return "";
    }

    width: parent ? parent.width : implicitWidth
    spacing: 0

    SettingsSlider {
        Layout.fillWidth: true
        title: nf.labelText
        comment: nf.entry ? (nf.entry.help || "") : ""
        value: nf.val
        minVal: nf.minV
        maxVal: nf.maxV
        stepSize: (nf.entry && nf.entry.stepSize !== undefined) ? nf.entry.stepSize : ((nf.entry && nf.entry.step !== undefined) ? nf.entry.step : 0)
        isInt: nf.isInt
        suffix: nf.entry ? (nf.entry.suffix || "") : ""
        syncFrom: nf.entry ? (nf.entry.syncFrom || "") : ""
        snapValues: (nf.entry && nf.entry.snapValues) ? nf.entry.snapValues : []
        snapThreshold: (nf.entry && nf.entry.snapThreshold !== undefined) ? nf.entry.snapThreshold : 5
        decimals: (nf.entry && nf.entry.decimals !== undefined) ? nf.entry.decimals : 2
        customValueText: nf.syncDisplayText
        active: !nf.isDisabled
        onMoved: newValue => {
            if (nf.entry && !nf.isDisabled)
                ConfigRegistry.setValue(nf.moduleId, nf.entry.key, newValue);
        }
    }
}
