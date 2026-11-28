import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

ColumnLayout {
    id: gammaRoot

    Layout.fillWidth: true
    spacing: 8

    SettingsSlider {
        title: I18n.t("config.displays.sunset_gamma", "Gamma")
        customValueText: DisplaysState.sunsetGamma + "%"
        minVal: 20
        maxVal: 100
        isInt: true
        value: DisplaysState.sunsetGamma
        onMoved: raw => DisplaysState.updateGammaLive(raw)
        onCommitted: raw => DisplaysState.persistGamma(raw)
    }

    SettingsSlider {
        title: I18n.t("config.displays.sunset_temp", "Temperatura de Color")
        customValueText: DisplaysState.sunsetTemp === 6600
            ? I18n.t("config.displays.sunset_temp_identity", "Por defecto")
            : (DisplaysState.sunsetTemp + " K")
        minVal: 1000
        maxVal: 10000
        isInt: true
        value: DisplaysState.sunsetTemp
        defaultVal: 6600
        showDefaultTick: true
        onMoved: raw => DisplaysState.updateTempLive(raw)
        onCommitted: raw => DisplaysState.persistTemp(raw)
    }
}
