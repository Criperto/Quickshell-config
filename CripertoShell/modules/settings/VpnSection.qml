import "."
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

ColumnLayout {
    id: vpnRoot

    required property ListModel vpnModel
    property string busyUuid: ""
    property string _errOut: ""

    signal statusMessage(string msg, bool ok)
    signal refreshRequested()

    function toggleVpn(uuid, name, currentlyActive) {
        if (!uuid || uuid === "" || vpnToggleProc.running) return;
        vpnRoot.busyUuid = uuid;
        vpnRoot._errOut = "";
        vpnToggleProc.targetName = name;
        vpnToggleProc.turningOn = !currentlyActive;
        vpnToggleProc.command = [
            "env", "LC_ALL=C.UTF-8", "nmcli", "connection",
            currentlyActive ? "down" : "up", "uuid", String(uuid)
        ];
        vpnToggleProc.running = true;
    }

    Process {
        id: vpnToggleProc
        property string targetName: ""
        property bool turningOn: false
        running: false
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim() !== "") vpnRoot._errOut = text.trim();
            }
        }
        onExited: (code, status) => {
            vpnRoot.busyUuid = "";
            if (code === 0) {
                var stateTxt = vpnToggleProc.turningOn
                    ? I18n.t("config.wifi.vpn_connected", "Conectada")
                    : I18n.t("config.wifi.vpn_disconnected", "Desconectada");
                vpnRoot.statusMessage(vpnToggleProc.targetName + ": " + stateTxt, true);
            } else {
                vpnRoot.statusMessage(
                    vpnRoot._errOut !== ""
                        ? vpnRoot._errOut
                        : I18n.t("config.wifi.vpn_toggle_error", "No se pudo cambiar el estado de la VPN."),
                    false
                );
            }
            vpnRoot.refreshRequested();
        }
    }

    Component.onDestruction: {
        vpnToggleProc.running = false;
    }

    Layout.fillWidth: true
    spacing: 6

    // Encabezado de sección
    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Image {
            width: 14
            height: 14
            source: Theme.iconsPath + "shield-lock.svg"
            sourceSize: Qt.size(14, 14)
            layer.enabled: true
            layer.effect: MultiEffect {
                colorization: 1
                colorizationColor: Theme.muted
            }
        }

        Text {
            text: (I18n.t("config.wifi.vpn_section", "VPN") + " (" + vpnRoot.vpnModel.count + ")").toUpperCase()
            color: Theme.muted
            font {
                pixelSize: 10
                bold: true
                family: Theme.fontFamily
                letterSpacing: 1.2
            }
        }
    }

    // Lista de perfiles VPN (sueltos)
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 2

        Repeater {
            model: vpnRoot.vpnModel

            delegate: Rectangle {
                id: vpnItem
                required property var model
                readonly property bool isBusy: vpnRoot.busyUuid === model.uuid

                Layout.fillWidth: true
                implicitHeight: 40
                radius: 8
                color: vpnHov.hovered
                    ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                    : "transparent"

                HoverHandler { id: vpnHov }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 6
                    spacing: 10

                    Image {
                        width: 15
                        height: 15
                        Layout.alignment: Qt.AlignVCenter
                        source: Theme.iconsPath + "shield-lock.svg"
                        sourceSize: Qt.size(15, 15)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: model.isActive ? Theme.success : Theme.muted
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 1

                        Text {
                            Layout.fillWidth: true
                            text: model.name
                            color: Theme.text
                            elide: Text.ElideRight
                            font {
                                pixelSize: 12
                                bold: model.isActive
                                family: Theme.fontFamily
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: vpnItem.isBusy
                                ? I18n.t("config.wifi.vpn_connecting", "Conectando…")
                                : model.isActive
                                    ? (I18n.t("config.wifi.vpn_connected", "Conectada")
                                        + (model.device !== "" ? " • " + model.device : ""))
                                    : I18n.t("config.wifi.vpn_disconnected", "Desconectada")
                            color: model.isActive ? Theme.success : Theme.muted
                            elide: Text.ElideRight
                            font {
                                pixelSize: 10
                                family: Theme.fontFamily
                            }
                        }
                    }

                    // Badge de tipo (WireGuard / VPN)
                    Rectangle {
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: vpnTypeLbl.implicitWidth + 10
                        implicitHeight: 18
                        radius: 4
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
                        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                        border.width: 1

                        Text {
                            id: vpnTypeLbl
                            anchors.centerIn: parent
                            text: model.vpnType === "wireguard"
                                ? I18n.t("config.wifi.vpn_wireguard", "WireGuard")
                                : I18n.t("config.wifi.vpn_tunnel", "VPN")
                            color: Theme.accent
                            font {
                                pixelSize: 9
                                bold: true
                                family: Theme.fontFamily
                            }
                        }
                    }

                    SettingsSwitch {
                        Layout.alignment: Qt.AlignVCenter
                        checked: !!model.isActive
                        enabled: !vpnItem.isBusy && !vpnToggleProc.running
                        onToggled: vpnRoot.toggleVpn(model.uuid, model.name, !!model.isActive)
                    }
                }
            }
        }
    }
}
