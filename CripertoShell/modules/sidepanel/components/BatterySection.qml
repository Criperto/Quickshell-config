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

            Item {
                id: pillItem

                property bool _isCharging: BatteryState.state === 1
                property bool showHealth: false

                width: 58
                height: 28
                Layout.alignment: Qt.AlignVCenter

                Timer {
                    id: healthRevertTimer

                    interval: 3000
                    repeat: false
                    onTriggered: pillItem.showHealth = false
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (BatteryState.healthPercentage > 0) {
                            pillItem.showHealth = !pillItem.showHealth;
                            if (pillItem.showHealth)
                                healthRevertTimer.restart();

                        }
                    }
                }

                ClippingRectangle {
                    anchors.fill: parent
                    radius: height / 2

                    Rectangle {
                        anchors.fill: parent
                        color: BatteryState.state === 1 ? Qt.hsva(Theme.color1.hsvHue, Theme.color1.hsvSaturation, Theme.color1.hsvValue * 0.5, 1) : Qt.hsva(Theme.color15.hsvHue, Theme.color15.hsvSaturation, Theme.color15.hsvValue * 0.4, 1)

                        Behavior on color {
                            enabled: Theme.animationsEnabled

                            ColorAnimation {
                                duration: 400
                            }

                        }

                    }

                    Rectangle {
                        id: pillFillRect

                        width: Math.max(0, Math.min(parent.width, parent.width * (BatteryState.percentage / 100)))
                        height: parent.height
                        anchors.left: parent.left
                        color: BatteryState.state === 1 ? Theme.color1 : Theme.color15

                        Behavior on width {
                            enabled: Theme.animationsEnabled

                            NumberAnimation {
                                duration: 600
                                easing.type: Easing.InOutQuad
                            }

                        }

                        Behavior on color {
                            enabled: Theme.animationsEnabled

                            ColorAnimation {
                                duration: 400
                            }

                        }

                    }

                    // Split-zone
                    Item {
                        id: splitZone

                        property real fillW: pillFillRect.width
                        property color fillColor: BatteryState.state === 1 ? Theme.color1 : Theme.color15
                        property color emptyColor: Qt.hsva(fillColor.hsvHue, fillColor.hsvSaturation, fillColor.hsvValue * (BatteryState.state === 1 ? 0.5 : 0.4), 1)
                        property color colorOnFill: (0.299 * fillColor.r + 0.587 * fillColor.g + 0.114 * fillColor.b) > 0.5 ? "#111111" : "#ffffff"
                        property color colorOnEmpty: (0.299 * emptyColor.r + 0.587 * emptyColor.g + 0.114 * emptyColor.b) > 0.5 ? "#111111" : "#ffffff"

                        anchors.fill: parent

                        // Zona izquierda
                        Item {
                            clip: true
                            x: 0
                            y: 0
                            width: splitZone.fillW
                            height: parent.height

                            Image {
                                x: (splitZone.width - 14) / 2
                                anchors.verticalCenter: parent.verticalCenter
                                width: 14
                                height: 14
                                sourceSize: Qt.size(14, 14)
                                source: Theme.iconsPath + "bolt.svg"
                                opacity: pillItem._isCharging && !pillItem.showHealth ? 1 : 0
                                visible: opacity > 0
                                layer.enabled: true

                                Behavior on opacity {
                                    enabled: Theme.animationsEnabled

                                    NumberAnimation {
                                        duration: 300
                                    }

                                }

                                layer.effect: MultiEffect {
                                    colorization: 1
                                    colorizationColor: splitZone.colorOnFill
                                }

                            }

                            Row {
                                x: (splitZone.width - implicitWidth) / 2
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2
                                opacity: (pillItem.showHealth || !pillItem._isCharging) && BatteryState.healthPercentage > 0 ? 1 : 0
                                visible: opacity > 0

                                Image {
                                    width: 10
                                    height: 10
                                    sourceSize: Qt.size(10, 10)
                                    source: Theme.iconsPath + "battery_plus.svg"
                                    anchors.verticalCenter: parent.verticalCenter
                                    layer.enabled: true

                                    layer.effect: MultiEffect {
                                        colorization: 1
                                        colorizationColor: splitZone.colorOnFill
                                    }

                                }

                                Text {
                                    text: Math.round(BatteryState.healthPercentage) + "%"
                                    color: splitZone.colorOnFill
                                    anchors.verticalCenter: parent.verticalCenter

                                    font {
                                        family: Theme.fontFamily
                                        pixelSize: Theme.fontSizeCaption
                                        bold: true
                                    }

                                }

                                Behavior on opacity {
                                    enabled: Theme.animationsEnabled

                                    NumberAnimation {
                                        duration: 300
                                    }

                                }

                            }

                        }

                        // Zona derecha
                        Item {
                            clip: true
                            x: splitZone.fillW
                            y: 0
                            width: splitZone.width - splitZone.fillW
                            height: parent.height

                            Image {
                                x: (splitZone.width - 14) / 2 - parent.x
                                anchors.verticalCenter: parent.verticalCenter
                                width: 14
                                height: 14
                                sourceSize: Qt.size(14, 14)
                                source: Theme.iconsPath + "bolt.svg"
                                opacity: pillItem._isCharging && !pillItem.showHealth ? 1 : 0
                                visible: opacity > 0
                                layer.enabled: true

                                Behavior on opacity {
                                    enabled: Theme.animationsEnabled

                                    NumberAnimation {
                                        duration: 300
                                    }

                                }

                                layer.effect: MultiEffect {
                                    colorization: 1
                                    colorizationColor: splitZone.colorOnEmpty
                                }

                            }

                            Row {
                                x: (splitZone.width - implicitWidth) / 2 - parent.x
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2
                                opacity: (pillItem.showHealth || !pillItem._isCharging) && BatteryState.healthPercentage > 0 ? 1 : 0
                                visible: opacity > 0

                                Image {
                                    width: 10
                                    height: 10
                                    sourceSize: Qt.size(10, 10)
                                    source: Theme.iconsPath + "battery_plus.svg"
                                    anchors.verticalCenter: parent.verticalCenter
                                    layer.enabled: true

                                    layer.effect: MultiEffect {
                                        colorization: 1
                                        colorizationColor: splitZone.colorOnEmpty
                                    }

                                }

                                Text {
                                    text: Math.round(BatteryState.healthPercentage) + "%"
                                    color: splitZone.colorOnEmpty
                                    anchors.verticalCenter: parent.verticalCenter

                                    font {
                                        family: Theme.fontFamily
                                        pixelSize: Theme.fontSizeCaption
                                        bold: true
                                    }

                                }

                                Behavior on opacity {
                                    enabled: Theme.animationsEnabled

                                    NumberAnimation {
                                        duration: 300
                                    }

                                }

                            }

                        }

                    }

                }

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
