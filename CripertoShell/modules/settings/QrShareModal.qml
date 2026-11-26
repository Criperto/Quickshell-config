import "."
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

Item {
    id: qrRoot

    property var contextMenu: null

    readonly property bool modalActive: qrShell.modalActive
    readonly property bool isShowing: qrShell.isShowing
    property string ssid: ""
    property string targetUuid: ""
    property string qrSvgData: ""
    property string qrPassword: ""
    property string keyMgmt: ""
    property bool showPassword: false
    property bool loading: false

    signal statusMessage(string msg, bool ok)

    anchors.fill: parent
    z: 100

    function _escapeWifiQr(str) {
        return String(str || "")
            .replace(/\\/g, "\\\\")
            .replace(/;/g, "\\;")
            .replace(/,/g, "\\,")
            .replace(/:/g, "\\:")
            .replace(/"/g, '\\"');
    }

    function open(ssidName, uuid, originItem) {
        if (!ssidName || ssidName === "") return;
        if (typeof DependencyService !== "undefined" && !DependencyService.require("qrencode", "Wi-Fi QR"))
            return;
        qrRoot.ssid = String(ssidName);
        qrRoot.targetUuid = String(uuid || "");
        qrRoot.qrSvgData = "";
        qrRoot.qrPassword = "";
        qrRoot.keyMgmt = "";
        qrRoot.showPassword = false;
        qrRoot.loading = true;

        pskProc.running = false;
        qrProc.running = false;

        var selector = qrRoot.targetUuid !== "" ? ["uuid", qrRoot.targetUuid] : ["id", qrRoot.ssid];
        pskProc.command = [
            "env", "LC_ALL=C.UTF-8", "nmcli", "-s", "-t",
            "-g", "802-11-wireless-security.key-mgmt,802-11-wireless-security.psk",
            "connection", "show"
        ].concat(selector);
        pskProc.running = true;
        qrShell.openFrom(originItem);
    }

    function close() {
        pskProc.running = false;
        qrProc.running = false;
        qrRoot.loading = false;
        qrShell.close();
    }

    Process {
        id: pskProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = (text || "").split(/\r?\n/);
                var mgmt = (lines[0] || "").trim().toLowerCase();
                var psk = (lines.length > 1 ? lines.slice(1).join("\n") : "").trim();
                qrRoot.keyMgmt = mgmt;
                qrRoot.qrPassword = psk;

                if (mgmt.indexOf("802-1x") !== -1 || mgmt.indexOf("wpa-eap") !== -1) {
                    qrRoot.loading = false;
                    qrRoot.statusMessage(I18n.t("config.wifi.qr_error", "No se pudo generar el QR."), false);
                    qrShell.close();
                    return;
                }

                var escSsid = qrRoot._escapeWifiQr(qrRoot.ssid);
                var payload = "";
                if (psk !== "") {
                    payload = "WIFI:T:WPA;S:" + escSsid + ";P:" + qrRoot._escapeWifiQr(psk) + ";;";
                } else {
                    payload = "WIFI:T:nopass;S:" + escSsid + ";;";
                }

                if (typeof DependencyService !== "undefined" && !DependencyService.require("qrencode", "Wi-Fi QR")) {
                    qrRoot.loading = false;
                    qrShell.close();
                    return;
                }

                qrProc.command = ["/bin/sh", "-c", "exec qrencode -o - -t SVG \"$1\"", "_", payload];
                qrProc.running = true;
            }
        }
        onExited: (code, status) => {
            if (code !== 0) {
                qrRoot.loading = false;
                qrRoot.statusMessage(I18n.t("config.wifi.qr_error", "No se pudo generar el QR."), false);
                qrShell.close();
            }
        }
    }

    Process {
        id: qrProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                qrRoot.loading = false;
                qrRoot.qrSvgData = (text || "").trim();
            }
        }
        onExited: (code, status) => {
            qrRoot.loading = false;
            if (code === 127 || code === 126) {
                qrRoot.qrSvgData = "";
                if (typeof DependencyService !== "undefined")
                    DependencyService.reportMissing("qrencode", "Wi-Fi QR");
                qrShell.close();
                return;
            }
            if (code !== 0 || qrRoot.qrSvgData === "") {
                qrRoot.statusMessage(I18n.t("config.wifi.qr_error", "No se pudo generar el QR."), false);
                qrShell.close();
            }
        }
    }

    Component.onDestruction: {
        pskProc.running = false;
        qrProc.running = false;
    }

    MorphModalShell {
        id: qrShell
        contextMenu: qrRoot.contextMenu
        maxModalWidth: 400
        maxModalHeight: 416
        originIconName: "qr-code.svg"
        onClosed: {
            pskProc.running = false;
            qrProc.running = false;
            qrRoot.loading = false;
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 24
            spacing: 0

            Text {
                Layout.fillWidth: true
                text: I18n.t("config.wifi.qr_title", "Compartir red")
                color: Theme.text
                horizontalAlignment: Text.AlignHCenter
                font {
                    pixelSize: 16
                    bold: true
                    family: Theme.fontFamilyDisplay
                }
            }

            Text {
                Layout.fillWidth: true
                Layout.topMargin: 4
                text: qrRoot.ssid
                color: Theme.accent
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                font {
                    pixelSize: 14
                    bold: true
                    family: Theme.fontFamily
                }
            }

            Item {
                Layout.fillHeight: true
                Layout.minimumHeight: 12
            }

            // Contenedor QR (Data URI SVG directo con píxeles nítidos)
            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 200
                implicitHeight: 200
                radius: 12
                color: "#ffffff"
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14)
                border.width: 1

                Image {
                    id: qrImage
                    anchors.fill: parent
                    anchors.margins: 10
                    visible: qrRoot.qrSvgData !== ""
                    source: qrRoot.qrSvgData !== ""
                        ? ("data:image/svg+xml;utf8," + encodeURIComponent(qrRoot.qrSvgData))
                        : ""
                    sourceSize: Qt.size(180, 180)
                    smooth: false
                    fillMode: Image.PreserveAspectFit
                }

                Text {
                    visible: qrRoot.qrSvgData === "" || qrImage.status === Image.Loading
                    anchors.centerIn: parent
                    text: I18n.t("config.wifi.generating_qr", "Generando código…")
                    color: "#222222"
                    font {
                        pixelSize: 12
                        family: Theme.fontFamily
                    }
                }
            }

            // Contraseña seleccionable reutilizando CustomTextCursor y ContextMenu
            Row {
                id: pwRow
                visible: qrRoot.qrPassword !== ""
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 16
                spacing: 8

                Text {
                    id: pwLabel
                    height: 28
                    verticalAlignment: Text.AlignVCenter
                    text: I18n.t("config.wifi.password_label", "Contraseña:")
                    color: Theme.muted
                    font {
                        pixelSize: 11
                        family: Theme.fontFamily
                    }
                }

                Rectangle {
                    id: pwSelectBox
                    readonly property real _h2: Theme.color2.hsvHue >= 0 ? Theme.color2.hsvHue : 0.0
                    width: {
                        var innerMax = Math.max(240, qrShell.targetWidth - 48);
                        var avail = Math.max(88, Math.min(184, innerMax - pwLabel.implicitWidth - pwToggleBtn.implicitWidth - 16));
                        return Math.min(avail, Math.max(88, Math.ceil(qrPwInput.contentWidth) + 18));
                    }
                    height: 28
                    radius: 7
                    color: Qt.hsva(_h2, Theme.color2.hsvSaturation, Theme.color2.hsvValue, 0.08)
                    border.color: qrPwInput.activeFocus
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                        : Qt.hsva(_h2, Theme.color2.hsvSaturation, Theme.color2.hsvValue, 0.24)
                    border.width: 1

                    TextInput {
                        id: qrPwInput
                        anchors.fill: parent
                        anchors.leftMargin: 9
                        anchors.rightMargin: 9
                        verticalAlignment: TextInput.AlignVCenter
                        horizontalAlignment: contentWidth <= width ? TextInput.AlignHCenter : TextInput.AlignLeft
                        readOnly: true
                        selectByMouse: true
                        activeFocusOnPress: true
                        clip: true
                        color: Theme.text
                        echoMode: qrRoot.showPassword ? TextInput.Normal : TextInput.Password
                        text: qrRoot.qrPassword
                        CustomTextCursor {}
                        font {
                            pixelSize: 11
                            bold: true
                            family: Theme.fontFamilyMonospace
                        }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.RightButton
                            cursorShape: Qt.IBeamCursor
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton && qrRoot.contextMenu) {
                                    qrPwInput.forceActiveFocus();
                                    var extra = [];
                                    if (!qrRoot.showPassword) {
                                        var pwWord = I18n.t("config.wifi.password_label", "Contraseña:").replace(":", "").trim();
                                        extra.push({
                                            text: I18n.t("common.actions.copy", "Copiar") + " (" + pwWord + ")",
                                            onTriggered: function() {
                                                Quickshell.execDetached(["wl-copy", qrRoot.qrPassword]);
                                                qrRoot.statusMessage(I18n.t("common.status.copied", "Copiado al portapapeles."), true);
                                            }
                                        });
                                    }
                                    qrRoot.contextMenu.open(qrPwInput, extra);
                                }
                            }
                        }
                    }
                }

                NetworkActionButton {
                    id: pwToggleBtn
                    text: qrRoot.showPassword ? I18n.t("config.wifi.hide", "Ocultar") : I18n.t("config.wifi.show", "Mostrar")
                    btnColor: Theme.accent
                    implicitHeight: 28
                    height: 28
                    fontSize: 11
                    horizontalPadding: 14
                    onClicked: {
                        qrRoot.showPassword = !qrRoot.showPassword;
                        if (qrRoot.showPassword) {
                            Qt.callLater(() => {
                                qrPwInput.forceActiveFocus();
                                qrPwInput.selectAll();
                            });
                        }
                    }
                }
            }

            Item {
                Layout.fillHeight: true
                Layout.minimumHeight: 14
            }

            NetworkActionButton {
                Layout.alignment: Qt.AlignHCenter
                text: I18n.t("config.wifi.close", "Cerrar")
                btnColor: Theme.color2
                subtle: true
                implicitHeight: 32
                onClicked: qrRoot.close()
            }
        }
    }
}
