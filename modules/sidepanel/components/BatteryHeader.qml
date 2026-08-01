// ─────────────────────────────────────────────────────────────────────────────
// BatteryHeader.qml — Encabezado superior de usuario / hora / estado de batería
// ─────────────────────────────────────────────────────────────────────────────

import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import "../../.."

RowLayout {
    id: root

    spacing: 12

    // Avatar o icono de usuario
    Rectangle {
        width: 42; height: 42; radius: 21
        color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)

        Image {
            anchors.centerIn: parent
            width: 22; height: 22
            source: Theme.iconsPath + "activity.svg"
            sourceSize: Qt.size(22, 22)
            layer.enabled: true
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: Theme.accent
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 2

        RowLayout {
            spacing: 8
            Text {
                text: UsersState.currentUsername !== "" ? UsersState.currentUsername : "Usuario"
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: 14; bold: true }
                elide: Text.ElideRight
            }
            Text {
                text: Math.round(BatteryState.percentage) + "%"
                color: Theme.accent
                font { family: Theme.fontFamily; pixelSize: 12; bold: true }
            }
        }

        Text {
            text: {
                if (BatteryState.state === 1) {
                    var rateStr = BatteryState.changeRate > 0 ? " a " + Math.round(BatteryState.changeRate) + "W" : ""
                    var timeStr = BatteryState.estimatedSeconds > 0 ? " - " + formatSeconds(BatteryState.estimatedSeconds) + " " + I18n.t("applets.battery.to_full", "para completar") : ""
                    return I18n.t("applets.battery.charging", "Cargando") + rateStr + timeStr
                } else if (BatteryState.state === 4) {
                    return I18n.t("applets.battery.full", "Completamente cargado")
                } else {
                    var disRateStr = BatteryState.changeRate < 0 ? " (" + Math.abs(Math.round(BatteryState.changeRate)) + "W)" : ""
                    var disTimeStr = BatteryState.estimatedSeconds > 0 ? " - " + formatSeconds(BatteryState.estimatedSeconds) + " " + I18n.t("applets.battery.remaining", "restantes") : ""
                    return I18n.t("common.states.disconnected", "Desconectado") + disRateStr + disTimeStr
                }
            }
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: 12 }
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
    }

    function formatSeconds(secs) {
        if (!secs || secs <= 0) return ""
        var m = Math.floor(secs / 60)
        var h = Math.floor(m / 60)
        m = m % 60
        if (h > 0) return h + "h " + m + "m"
        return m + " min"
    }
}
