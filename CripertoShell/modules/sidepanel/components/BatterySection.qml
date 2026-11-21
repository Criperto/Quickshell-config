import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import CripertoShell 1.0
import Quickshell.Widgets

Item {
    id: batteryCard

    function formatSeconds(secs) {
        if (!secs || secs <= 0)
            return "";

        var m = Math.floor(secs / 60);
        var h = Math.floor(m / 60);
        m = m % 60;
        if (h > 0)
            return h + "h " + m + "m";

        return m + " min";
    }

    Layout.fillWidth: true
    visible: BatteryState.hasBattery
    implicitHeight: visible ? batteryLayout.implicitHeight : 0

    ColumnLayout {
        id: batteryLayout

        spacing: 4

        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: Math.round(BatteryState.percentage) + "%"
                color: Theme.text

                font {
                    family: Theme.fontFamily
                    pixelSize: Math.round(42 * Theme.fontSizeScale)
                    bold: true
                }

            }

            Item {
                Layout.fillWidth: true
            }

            BatteryPill {
                Layout.alignment: Qt.AlignVCenter
            }

        }

        Text {
            text: {
                if (BatteryState.state === 1) {
                    var rateStr = BatteryState.changeRate > 0 ? " a " + Math.round(BatteryState.changeRate) + "W" : "";
                    var timeStr = BatteryState.estimatedSeconds > 0 ? " - " + formatSeconds(BatteryState.estimatedSeconds) + " " + I18n.t("applets.battery.to_full", "para completar") : "";
                    return I18n.t("applets.battery.charging", "Cargando") + rateStr + timeStr;
                } else if (BatteryState.state === 4) {
                    return I18n.t("applets.battery.full", "Completamente cargado");
                } else {
                    var disRateStr = BatteryState.changeRate < 0 ? " (" + Math.abs(Math.round(BatteryState.changeRate)) + "W)" : "";
                    var disTimeStr = BatteryState.estimatedSeconds > 0 ? " - " + formatSeconds(BatteryState.estimatedSeconds) + " " + I18n.t("applets.battery.remaining", "restantes") : "";
                    return I18n.t("common.states.disconnected", "Desconectado") + disRateStr + disTimeStr;
                }
            }
            color: Theme.muted
            elide: Text.ElideRight
            Layout.fillWidth: true

            font {
                family: Theme.fontFamily
                pixelSize: Theme.fontSizeBody
            }

        }

    }

}
