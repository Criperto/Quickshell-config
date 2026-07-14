// WifiManager.qml — gestión completa de WiFi para la Config App.
// Lógica de WifiApplet.qml (lista + conexión + password) + Hotspot,
// redes guardadas, compartir QR y WiFi Direct (best-effort).

import "."
import ".."
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Widgets
import quickshell 1.0

Item {
    // hotspotEditSsid/Pass viven en ConfigAppState para sobrevivir recargas del módulo
    // ──────────────────────────────────────────────────────────────────────────
    // PROCESOS
    // ──────────────────────────────────────────────────────────────────────────
    // ──────────────────────────────────────────────────────────────────────────
    // FUNCIONES
    // ──────────────────────────────────────────────────────────────────────────

    id: root

    // ── Estado conexión (lift de WifiApplet) ──────────────────────────────────
    property bool connecting: false
    property bool verifying: false
    property string connectTarget: ""
    property bool needsPassword: false
    property string connectError: ""
    property string connectSuccess: ""
    property bool connectTimedOut: false
    property bool verifyTimedOut: false
    // Radio WiFi (bindings rompibles)
    property bool wifiEnabled: WifiState.wifiEnabled
    property bool wifiAvailable: WifiState.wifiAvailable
    // Estado de lista
    property bool listing: false
    property bool firstLoad: true
    property bool rescanning: false
    property bool manualRescan: false
    property var listBuffer: []
    property var savedConnections: ({
    })
    // QR overlay
    property bool qrVisible: false
    property string qrSvgData: ""
    property string qrPassword: ""
    property bool qrShowPassword: false
    // Hotspot
    property string hotspotIface: ""
    property bool hotspotActive: false
    property string hotspotSsid: ""
    property string hotspotPass: ""
    // WiFi Direct
    property bool p2pSupported: false
    property bool p2pScanning: false
    property string connectOutput: ""
    property string verifyOutput: ""
    // ── Saved networks list ──────────────────────────────────────────────────
    property var savedBuffer: []

    function showStatus(msg, ok) {
        if (ok) {
            root.connectSuccess = msg;
            root.connectError = "";
        } else {
            root.connectError = msg;
            root.connectSuccess = "";
        }
        successClearTimer.restart();
    }

    function forgetSaved(name) {
        if (forgetProc.running)
            return ;

        forgetProc.targetName = name;
        forgetProc.environment = {
            "WSSID": String(name)
        };
        forgetProc.command = ["/bin/sh", "-c", 'LC_ALL=C nmcli connection delete "$WSSID" 2>&1'];
        forgetProc.running = true;
    }

    function connectSaved(name) {
        if (connectSavedProc.running)
            return ;

        connectSavedProc.environment = {
            "WSSID": String(name)
        };
        connectSavedProc.command = ["/bin/sh", "-c", 'LC_ALL=C nmcli connection up "$WSSID" 2>&1'];
        connectSavedProc.running = true;
    }

    function openQrShare() {
        if (!WifiState.isConnected)
            return ;

        root.qrSvgData = "";
        root.qrPassword = "";
        root.qrVisible = true;
        pskProc.environment = {
            "WSSID": String(WifiState.currentSsid)
        };
        pskProc.command = ["/bin/sh", "-c", 'LC_ALL=C nmcli -s -t -g 802-11-wireless-security.psk connection show id "$WSSID" 2>/dev/null'];
        pskProc.running = true;
    }

    function toggleHotspot() {
        if (hotspotToggleProc.running)
            return ;

        if (root.hotspotActive) {
            hotspotToggleProc.environment = {
                "WSSID": String(root.hotspotSsid)
            };
            hotspotToggleProc.command = ["/bin/sh", "-c", 'LC_ALL=C nmcli connection down "$WSSID" 2>&1 || LC_ALL=C nmcli connection down Hotspot 2>&1'];
        } else {
            if (root.hotspotIface === "")
                return ;

            var ssid = ConfigAppState.hotspotEditSsid !== "" ? ConfigAppState.hotspotEditSsid : "Quickshell-Hotspot";
            var pass = ConfigAppState.hotspotEditPass !== "" ? ConfigAppState.hotspotEditPass : _randomHexPass();
            ConfigAppState.hotspotEditPass = pass;
            hotspotToggleProc.environment = {
                "WIFACE": String(root.hotspotIface),
                "WSSID": String(ssid),
                "WPASS": String(pass)
            };
            hotspotToggleProc.command = ["/bin/sh", "-c", 'LC_ALL=C nmcli device wifi hotspot ifname "$WIFACE" ssid "$WSSID" password "$WPASS" 2>&1'];
        }
        hotspotToggleProc.running = true;
    }

    function _randomHexPass() {
        var chars = "0123456789abcdef";
        var s = "";
        for (var i = 0; i < 12; i++) s += chars[Math.floor(Math.random() * 16)]
        return s;
    }

    function p2pStartScan() {
        if (root.p2pScanning || root.hotspotIface === "")
            return ;

        root.p2pScanning = true;
        p2pScanProc.environment = {
            "WIFACE": String(root.hotspotIface)
        };
        p2pScanProc.command = ["/bin/sh", "-c", 'wpa_cli -i "$WIFACE" p2p_find 15 2>&1 >/dev/null; sleep 1'];
        p2pPeersProc.environment = {
            "WIFACE": String(root.hotspotIface)
        };
        p2pPeersProc.command = ["/bin/sh", "-c", 'wpa_cli -i "$WIFACE" p2p_peers 2>/dev/null'];
        p2pScanProc.running = true;
    }

    function parseList() {
        var seen = {
        };
        for (var i = 0; i < listBuffer.length; i++) {
            var line = listBuffer[i];
            var parts = line.split(":");
            if (parts.length < 4)
                continue;

            var inUse = (parts[0] === "*");
            var security = parts[parts.length - 1].trim();
            var signal = parseInt(parts[parts.length - 2]);
            var ssid = parts.slice(1, parts.length - 2).join(":");
            if (ssid === "" || isNaN(signal))
                continue;

            if (seen[ssid])
                continue;

            seen[ssid] = true;
            wifiModel.append({
                "ssid": ssid,
                "signal": signal,
                "security": security,
                "inUse": inUse
            });
        }
    }

    function isOpen(security) {
        var s = security.toLowerCase();
        return s === "--" || s === "" || s === "none";
    }

    function isSaved(ssid) {
        return savedConnections[ssid] === true;
    }

    function tryConnect(ssid, password) {
        var env = {
            "WSSID": String(ssid)
        };
        var cmd;
        if (isSaved(ssid)) {
            cmd = 'LC_ALL=C nmcli connection up "$WSSID" 2>&1';
        } else if (password && password !== "") {
            env.WPASS = String(password);
            cmd = 'LC_ALL=C nmcli dev wifi connect "$WSSID" password "$WPASS" 2>&1';
        } else {
            cmd = 'LC_ALL=C nmcli dev wifi connect "$WSSID" 2>&1';
        }
        connectProc.environment = env;
        connectProc.command = ["/bin/sh", "-c", cmd];
        connectProc.running = true;
    }

    function wifiHeaderIcon() {
        if (!WifiState.isConnected)
            return Theme.iconsPath + "wifi-off.svg";

        if (WifiState.signalLevel === 1)
            return Theme.iconsPath + "wifi-1.svg";

        if (WifiState.signalLevel === 2)
            return Theme.iconsPath + "wifi-2.svg";

        return Theme.iconsPath + "wifi-3.svg";
    }

    function _consumeAutoSelect() {
        var ssid = ConfigAppState.wifiAutoSelectSsid;
        if (ssid === "")
            return ;

        root.connectTarget = ssid;
        if (ConfigAppState.wifiAutoOpenPassword)
            root.needsPassword = true;

        ConfigAppState.wifiAutoSelectSsid = "";
        ConfigAppState.wifiAutoOpenPassword = false;
    }

    Component.onCompleted: {
        savedProc.running = true;
        savedListProc.running = true;
        rescanProc.running = true;
        hotspotStatusProc.running = true;
        p2pProbeProc.running = true;
        _consumeAutoSelect();
    }

    ListModel {
        id: wifiModel
    }

    ListModel {
        id: savedModel
    }

    ListModel {
        id: p2pPeersModel
    }

    Process {
        id: listProc

        command: ["/bin/sh", "-c", "LC_ALL=C nmcli -t -e no -f IN-USE,SSID,SIGNAL,SECURITY dev wifi list --rescan no 2>/dev/null"]
        running: false
        onRunningChanged: {
            if (running) {
                root.listBuffer = [];
                wifiModel.clear();
                root.listing = true;
            } else {
                root.parseList();
                root.listing = false;
                root.manualRescan = false;
                if (root.firstLoad)
                    root.firstLoad = false;

            }
        }

        stdout: SplitParser {
            onRead: (line) => {
                if (line.trim() !== "")
                    root.listBuffer.push(line);

            }
        }

    }

    Process {
        id: rescanProc

        command: ["/bin/sh", "-c", "LC_ALL=C nmcli dev wifi rescan 2>/dev/null"]
        running: false
        onRunningChanged: {
            if (running)
                root.rescanning = true;
            else
                rescanDelayTimer.restart();
        }
    }

    Timer {
        id: rescanDelayTimer

        interval: 2000
        repeat: false
        onTriggered: {
            root.rescanning = false;
            listProc.running = true;
        }
    }

    Process {
        id: savedProc

        command: ["/bin/sh", "-c", "LC_ALL=C nmcli -t -f NAME connection show 2>/dev/null"]
        running: false
        onRunningChanged: {
            if (!running)
                listProc.running = true;

        }

        stdout: SplitParser {
            onRead: (line) => {
                var n = line.trim();
                if (n !== "") {
                    var o = root.savedConnections;
                    o[n] = true;
                    root.savedConnections = o;
                }
            }
        }

    }

    Process {
        id: connectProc

        command: ["/bin/sh", "-c", "echo"]
        running: false
        onRunningChanged: {
            if (running) {
                root.connectOutput = "";
                root.connecting = true;
                root.connectError = "";
                root.connectSuccess = "";
                connectTimeoutTimer.restart();
            } else {
                connectTimeoutTimer.stop();
                root.connecting = false;
                connectProc.environment = ({
                });
                if (root.connectTimedOut) {
                    root.connectTimedOut = false;
                    root.connectError = I18n.t("config.wifi.connect_timeout", "Tiempo de espera agotado al conectar");
                    return ;
                }
                var out = root.connectOutput.toLowerCase();
                if (out.includes("successfully") || out.includes("activated")) {
                    root.connectSuccess = root.connectTarget;
                    root.needsPassword = false;
                    successClearTimer.restart();
                    Qt.callLater(() => {
                        listProc.running = true;
                        savedListProc.running = true;
                    });
                } else {
                    root.verifying = true;
                    verifyTimer.restart();
                }
            }
        }

        stdout: SplitParser {
            onRead: (line) => {
                return root.connectOutput += line + "\n";
            }
        }

    }

    Timer {
        id: connectTimeoutTimer

        interval: 30000
        repeat: false
        onTriggered: {
            if (connectProc.running) {
                root.connectTimedOut = true;
                connectProc.running = false;
            }
        }
    }

    Process {
        id: verifyProc

        command: ["/bin/sh", "-c", "LC_ALL=C nmcli -t -e no -f IN-USE,SSID dev wifi list --rescan no 2>/dev/null"]
        running: false
        onRunningChanged: {
            if (running) {
                root.verifyOutput = "";
                verifyTimeoutTimer.restart();
            } else {
                verifyTimeoutTimer.stop();
                root.verifying = false;
                if (root.verifyTimedOut) {
                    root.verifyTimedOut = false;
                    root.connectError = I18n.t("config.wifi.verify_timeout", "Tiempo de espera agotado al verificar");
                    return ;
                }
                var lines = root.verifyOutput.split("\n");
                var target = root.connectTarget;
                var ok = false;
                for (var i = 0; i < lines.length; i++) {
                    var parts = lines[i].split(":");
                    if (parts.length >= 2 && parts[0] === "*") {
                        if (parts.slice(1).join(":") === target) {
                            ok = true;
                            break;
                        }
                    }
                }
                if (ok) {
                    root.connectSuccess = target;
                    root.connectError = "";
                    root.needsPassword = false;
                    successClearTimer.restart();
                    Qt.callLater(() => {
                        listProc.running = true;
                        savedListProc.running = true;
                    });
                } else {
                    root.connectError = I18n.t("config.wifi.connect_wrong_pw", "No se pudo conectar. Verificá la contraseña.");
                }
            }
        }

        stdout: SplitParser {
            onRead: (line) => {
                return root.verifyOutput += line + "\n";
            }
        }

    }

    Timer {
        id: verifyTimer

        interval: 2000
        repeat: false
        onTriggered: verifyProc.running = true
    }

    Timer {
        id: verifyTimeoutTimer

        interval: 10000
        repeat: false
        onTriggered: {
            if (verifyProc.running) {
                root.verifyTimedOut = true;
                verifyProc.running = false;
            }
        }
    }

    Timer {
        id: successClearTimer

        interval: 4000
        repeat: false
        onTriggered: {
            root.connectSuccess = "";
            root.connectError = "";
        }
    }

    Process {
        id: savedListProc

        command: ["/bin/sh", "-c", "LC_ALL=C nmcli -t -f NAME,TYPE connection show 2>/dev/null | awk -F: '$2==\"802-11-wireless\"{print $1}'"]
        running: false
        onRunningChanged: {
            if (running) {
                root.savedBuffer = [];
            } else {
                savedModel.clear();
                for (var i = 0; i < root.savedBuffer.length; i++) {
                    var name = root.savedBuffer[i];
                    var isActive = (WifiState.currentSsid === name);
                    savedModel.append({
                        "name": name,
                        "isActive": isActive
                    });
                }
            }
        }

        stdout: SplitParser {
            onRead: (line) => {
                if (line.trim() !== "")
                    root.savedBuffer.push(line.trim());

            }
        }

    }

    Process {
        id: forgetProc

        property string targetName: ""
        property string out: ""

        command: ["/bin/sh", "-c", "echo"]
        running: false
        onExited: (code, status) => {
            if (code === 0) {
                root.showStatus(I18n.t("config.wifi.network_removed", "Red eliminada: {ssid}").replace("{ssid}", forgetProc.targetName), true);
                for (var i = 0; i < savedModel.count; i++) {
                    if (savedModel.get(i).name === forgetProc.targetName) {
                        savedModel.remove(i);
                        break;
                    }
                }
                var o = root.savedConnections;
                delete o[forgetProc.targetName];
                root.savedConnections = o;
            } else {
                root.showStatus(I18n.t("config.wifi.forget_error", "No se pudo eliminar la red."), false);
            }
            forgetProc.out = "";
            Qt.callLater(() => {
                return listProc.running = true;
            });
        }

        stdout: SplitParser {
            onRead: (line) => {
                return forgetProc.out += line + "\n";
            }
        }

    }

    Process {
        id: connectSavedProc

        command: ["/bin/sh", "-c", "echo"]
        running: false
        onExited: (code, status) => {
            if (code === 0)
                root.showStatus(I18n.t("config.wifi.connected", "Conectado."), true);
            else
                root.showStatus(I18n.t("config.wifi.connect_error", "No se pudo conectar."), false);
            Qt.callLater(() => {
                return listProc.running = true;
            });
        }
    }

    // ── QR code para red activa ──────────────────────────────────────────────
    Process {
        id: qrProc

        command: ["/bin/sh", "-c", "echo"]
        running: false
        onExited: (code, status) => {
            if (code !== 0 || root.qrSvgData === "") {
                root.showStatus(I18n.t("config.wifi.forget_error", "No se pudo generar el QR."), false);
                root.qrVisible = false;
            }
        }

        stdout: StdioCollector {
            onStreamFinished: {
                root.qrSvgData = text;
            }
        }

    }

    Process {
        id: pskProc

        command: ["/bin/sh", "-c", "echo"]
        running: false

        stdout: StdioCollector {
            onStreamFinished: {
                root.qrPassword = text.trim();
                // Generar QR ahora que tenemos password
                qrProc.environment = {
                    "WSSID": String(WifiState.currentSsid),
                    "WPSK": String(root.qrPassword)
                };
                qrProc.command = ["/bin/sh", "-c", 'qrencode -o - -t SVG "WIFI:T:WPA;S:${WSSID};P:${WPSK};;"'];
                qrProc.running = true;
            }
        }

    }

    // ── Hotspot ──────────────────────────────────────────────────────────────
    Process {
        id: hotspotStatusProc

        property string buf: ""

        command: ["/bin/sh", "-c", "IFACE=$(LC_ALL=C nmcli -t -g DEVICE,TYPE device 2>/dev/null | awk -F: '$2==\"wifi\"{print $1; exit}'); " + "echo \"IFACE:$IFACE\"; " + "ACTIVE=$(LC_ALL=C nmcli -t -f NAME,TYPE,STATE connection show --active 2>/dev/null | " + "  awk -F: '$2==\"802-11-wireless\" && $3==\"activated\"{print $1}'); " + "for c in $ACTIVE; do " + "  MODE=$(LC_ALL=C nmcli -t -g 802-11-wireless.mode connection show id \"$c\" 2>/dev/null); " + "  if [ \"$MODE\" = \"ap\" ]; then " + "    SSID=$(LC_ALL=C nmcli -t -g 802-11-wireless.ssid connection show id \"$c\" 2>/dev/null); " + "    PSK=$(LC_ALL=C nmcli -s -t -g 802-11-wireless-security.psk connection show id \"$c\" 2>/dev/null); " + "    echo \"HOTSPOT:$c:$SSID:$PSK\"; " + "  fi; " + "done"]
        running: false
        onRunningChanged: {
            if (running) {
                buf = "";
            } else {
                var lines = buf.split("\n");
                var foundHotspot = false;
                for (var i = 0; i < lines.length; i++) {
                    var l = lines[i];
                    if (l.startsWith("IFACE:")) {
                        root.hotspotIface = l.substring(6).trim();
                    } else if (l.startsWith("HOTSPOT:")) {
                        var parts = l.substring(8).split(":");
                        if (parts.length >= 3) {
                            root.hotspotSsid = parts[1];
                            root.hotspotPass = parts.slice(2).join(":");
                            foundHotspot = true;
                        }
                    }
                }
                root.hotspotActive = foundHotspot;
                if (!foundHotspot) {
                    root.hotspotSsid = "";
                    root.hotspotPass = "";
                }
            }
        }

        stdout: SplitParser {
            onRead: (line) => {
                return hotspotStatusProc.buf += line + "\n";
            }
        }

    }

    Process {
        id: hotspotToggleProc

        command: ["/bin/sh", "-c", "echo"]
        running: false
        onExited: (code, status) => {
            hotspotToggleProc.environment = ({
            });
            Qt.callLater(() => {
                return hotspotStatusProc.running = true;
            });
            if (code === 0)
                root.showStatus(root.hotspotActive ? I18n.t("config.wifi.hotspot_disabled", "Hotspot desactivado.") : I18n.t("config.wifi.hotspot_enabled", "Hotspot activado."), true);
            else
                root.showStatus(I18n.t("config.wifi.hotspot_error", "Falló la operación de hotspot."), false);
        }
    }

    // ── WiFi Direct probe ────────────────────────────────────────────────────
    Process {
        id: p2pProbeProc

        property string out: ""

        command: ["/bin/sh", "-c", "iw list 2>/dev/null | grep -qE 'P2P-client|P2P-GO' && echo YES || echo NO"]
        running: false
        onRunningChanged: {
            if (running)
                out = "";
            else
                root.p2pSupported = (out === "YES");
        }

        stdout: SplitParser {
            onRead: (line) => {
                return p2pProbeProc.out = line.trim();
            }
        }

    }

    Process {
        id: p2pScanProc

        command: ["/bin/sh", "-c", "echo"]
        running: false
        onExited: (code, status) => {
            root.p2pScanning = false;
            if (code === 0)
                p2pPeersProc.running = true;
            else
                root.showStatus(I18n.t("config.wifi.p2p_error", "WiFi Direct: falló el escaneo (requiere permisos)."), false);
        }
    }

    Process {
        id: p2pPeersProc

        property string buf: ""

        command: ["/bin/sh", "-c", "echo"]
        running: false
        onRunningChanged: {
            if (running) {
                buf = "";
            } else {
                p2pPeersModel.clear();
                var lines = buf.split("\n");
                for (var i = 0; i < lines.length; i++) {
                    var mac = lines[i].trim();
                    if (/^[0-9A-Fa-f:]{17}$/.test(mac))
                        p2pPeersModel.append({
                        "mac": mac,
                        "name": mac
                    });

                }
            }
        }

        stdout: SplitParser {
            onRead: (line) => {
                return p2pPeersProc.buf += line + "\n";
            }
        }

    }

    Connections {
        function onWifiAutoSelectSsidChanged() {
            root._consumeAutoSelect();
        }

        target: ConfigAppState
    }

    Connections {
        function onCurrentSsidChanged() {
            savedListProc.running = true;
        }

        target: WifiState
    }

    // ── UI Layout ─────────────────────────────────────────────────────────────
    Flickable {
        anchors.fill: parent
        contentHeight: mainCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        layer.enabled: root.qrVisible

        ColumnLayout {
            id: mainCol

            x: 10
            width: parent.width - 22
            spacing: 12

            // ── Header ────────────────────────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 2
                spacing: 4

                Text {
                    text: I18n.t("config.wifi.title", "WiFi")
                    color: Theme.text
                    font.pixelSize: 22
                    font.bold: true
                    font.family: Theme.fontFamilyDisplay
                }

                Text {
                    text: I18n.t("config.wifi.subtitle", "Gestión de redes inalámbricas")
                    color: Theme.muted
                    font.pixelSize: 12
                    font.family: Theme.fontFamily
                }

            }

            // ── Bento Card 1: WiFi Status & Active Connection ────────────────
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: card1Col.implicitHeight + 24
                radius: 12
                color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.03), 1)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                border.width: 1

                ColumnLayout {
                    id: card1Col

                    spacing: 12

                    anchors {
                        fill: parent
                        margins: 12
                    }

                    // Card Title / Header
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Image {
                            width: 16
                            height: 16
                            source: root.wifiHeaderIcon()
                            sourceSize: Qt.size(16, 16)
                            layer.enabled: true

                            layer.effect: MultiEffect {
                                colorization: 1
                                colorizationColor: root.wifiEnabled ? Theme.accent : Theme.muted
                            }

                        }

                        Text {
                            text: I18n.t("config.wifi.card_status", "Estado de Conexión")
                            color: Theme.text

                            font {
                                pixelSize: 13
                                bold: true
                                family: Theme.fontFamily
                            }

                        }

                    }

                    // FormRow: WiFi switch
                    FormRow {
                        title: I18n.t("config.wifi.title", "WiFi")
                        comment: !root.wifiAvailable ? I18n.t("config.wifi.unavailable", "no disponible") : root.wifiEnabled ? I18n.t("config.wifi.enabled", "encendido") : I18n.t("config.wifi.disabled", "apagado")

                        FormSwitch {
                            checked: root.wifiEnabled
                            enabled: root.wifiAvailable
                            onToggled: Networking.wifiEnabled = !Networking.wifiEnabled
                        }

                    }

                    // Active network (if connected)
                    Rectangle {
                        visible: root.wifiEnabled && WifiState.isConnected
                        Layout.fillWidth: true
                        implicitHeight: activeNetCol.implicitHeight + 16
                        radius: 8
                        color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.07), 1)
                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                        border.width: 1

                        ColumnLayout {
                            id: activeNetCol

                            spacing: 8

                            anchors {
                                fill: parent
                                margins: 10
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                Image {
                                    width: 18
                                    height: 18
                                    source: Theme.iconsPath + "wifi-3.svg"
                                    sourceSize: Qt.size(18, 18)
                                    layer.enabled: true

                                    layer.effect: MultiEffect {
                                        colorization: 1
                                        colorizationColor: Theme.success
                                    }

                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Text {
                                        Layout.fillWidth: true
                                        text: WifiState.currentSsid
                                        color: Theme.success
                                        elide: Text.ElideRight

                                        font {
                                            pixelSize: 13
                                            bold: true
                                            family: Theme.fontFamily
                                        }

                                    }

                                    Text {
                                        text: WifiState.hasInternet ? I18n.t("config.wifi.connected", "Conectado") : I18n.t("config.wifi.connected_no_internet", "Conectado sin internet")
                                        color: WifiState.hasInternet ? Theme.muted : Theme.warning

                                        font {
                                            pixelSize: 10
                                            family: Theme.fontFamily
                                        }

                                    }

                                }

                            }

                            // Share via QR button
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 30
                                radius: 6
                                color: activeQrMa.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), 0.65) : activeQrHov.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.2)
                                scale: activeQrMa.pressed ? 0.97 : 1

                                HoverHandler {
                                    id: activeQrHov
                                }

                                RowLayout {
                                    anchors.centerIn: parent
                                    spacing: 6

                                    Image {
                                        width: 12
                                        height: 12
                                        sourceSize: Qt.size(12, 12)
                                        source: Theme.iconsPath + "qr-code.svg"
                                        layer.enabled: true

                                        layer.effect: MultiEffect {
                                            colorization: 1
                                            colorizationColor: Theme.accent
                                        }

                                    }

                                    Text {
                                        text: I18n.t("config.wifi.share_qr_btn", "Compartir red con código QR")
                                        color: Theme.accent

                                        font {
                                            pixelSize: 11
                                            bold: true
                                            family: Theme.fontFamily
                                        }

                                    }

                                }

                                MouseArea {
                                    id: activeQrMa

                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.openQrShare()
                                }

                                Behavior on color {
                                    enabled: !GamemodeService.gamemodeActive

                                    ColorAnimation {
                                        duration: 80
                                    }

                                }

                                Behavior on scale {
                                    enabled: !GamemodeService.gamemodeActive

                                    NumberAnimation {
                                        duration: 80
                                        easing.type: Easing.OutCubic
                                    }

                                }

                            }

                        }

                    }

                }

            }

            // ── Bento Card 2: Available Networks ─────────────────────────────
            Rectangle {
                visible: root.wifiAvailable && root.wifiEnabled
                Layout.fillWidth: true
                implicitHeight: card2Col.implicitHeight + 24
                radius: 12
                color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.03), 1)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                border.width: 1

                ColumnLayout {
                    id: card2Col

                    spacing: 12

                    anchors {
                        fill: parent
                        margins: 12
                    }

                    // Card Title / Header
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Image {
                            width: 16
                            height: 16
                            source: Theme.iconsPath + "wifi-3.svg"
                            sourceSize: Qt.size(16, 16)
                            layer.enabled: true

                            layer.effect: MultiEffect {
                                colorization: 1
                                colorizationColor: Theme.accent
                            }

                        }

                        Text {
                            text: I18n.t("config.wifi.available_networks", "Redes disponibles")
                            color: Theme.text

                            font {
                                pixelSize: 13
                                bold: true
                                family: Theme.fontFamily
                            }

                        }

                        Item {
                            Layout.fillWidth: true
                        }

                        // Scan networks button inside Card header
                        Rectangle {
                            implicitWidth: scanLabel.implicitWidth + 24
                            implicitHeight: 26
                            radius: 6
                            color: scanMa.pressed && !root.rescanning ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), 0.65) : scanHov.containsMouse && !root.rescanning ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.16)
                            scale: scanMa.pressed && !root.rescanning ? 0.96 : 1

                            HoverHandler {
                                id: scanHov
                            }

                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 6

                                Image {
                                    id: scanIcon

                                    width: 12
                                    height: 12
                                    sourceSize: Qt.size(12, 12)
                                    source: Theme.iconsPath + "refresh.svg"
                                    layer.enabled: true

                                    NumberAnimation {
                                        target: scanIcon
                                        property: "rotation"
                                        from: 0
                                        to: 360
                                        duration: 900
                                        loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                                        running: root.rescanning || root.listing
                                        onStopped: scanIcon.rotation = 0
                                    }

                                    layer.effect: MultiEffect {
                                        colorization: 1
                                        colorizationColor: Theme.accent
                                    }

                                }

                                Text {
                                    id: scanLabel

                                    text: (root.rescanning || root.listing) ? I18n.t("config.wifi.searching", "Buscando…") : I18n.t("config.wifi.search", "Buscar")
                                    color: Theme.accent

                                    font {
                                        pixelSize: 11
                                        bold: true
                                        family: Theme.fontFamily
                                    }

                                }

                            }

                            MouseArea {
                                id: scanMa

                                anchors.fill: parent
                                cursorShape: !root.rescanning ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: {
                                    if (!root.rescanning && !rescanProc.running) {
                                        root.manualRescan = true;
                                        rescanProc.running = true;
                                    }
                                }
                            }

                            Behavior on color {
                                enabled: !GamemodeService.gamemodeActive

                                ColorAnimation {
                                    duration: 80
                                }

                            }

                            Behavior on scale {
                                enabled: !GamemodeService.gamemodeActive

                                NumberAnimation {
                                    duration: 80
                                    easing.type: Easing.OutCubic
                                }

                            }

                        }

                    }

                    // Connecting/Verifying status banners
                    Text {
                        visible: root.connecting || root.verifying
                        Layout.fillWidth: true
                        text: root.verifying ? I18n.t("config.wifi.verifying_connection", "Verificando conexión…") : I18n.t("config.wifi.connecting_to", "Conectando a \"{ssid}\"…").replace("{ssid}", root.connectTarget)
                        color: Theme.warning

                        font {
                            pixelSize: 11
                            family: Theme.fontFamily
                            bold: true
                        }

                    }

                    Text {
                        visible: root.connectSuccess !== ""
                        Layout.fillWidth: true
                        text: I18n.t("config.wifi.connected_to", "✓  Conectado a \"{ssid}\"").replace("{ssid}", root.connectSuccess)
                        color: Theme.success
                        wrapMode: Text.WordWrap

                        font {
                            pixelSize: 11
                            family: Theme.fontFamily
                            bold: true
                        }

                    }

                    Text {
                        visible: root.connectError !== ""
                        Layout.fillWidth: true
                        text: "✗  " + root.connectError
                        color: Theme.warning
                        wrapMode: Text.WordWrap

                        font {
                            pixelSize: 11
                            family: Theme.fontFamily
                            bold: true
                        }

                    }

                    // Empty networks list
                    Text {
                        visible: !root.listing && wifiModel.count === 0
                        Layout.fillWidth: true
                        text: I18n.t("config.wifi.no_networks", "No se encontraron redes")
                        color: Theme.muted
                        horizontalAlignment: Text.AlignHCenter

                        font {
                            pixelSize: 12
                            family: Theme.fontFamily
                        }

                    }

                    // Network list
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Repeater {
                            model: wifiModel

                            delegate: Rectangle {
                                id: netItem

                                readonly property bool pwActive: root.needsPassword && root.connectTarget === model.ssid

                                Layout.fillWidth: true
                                implicitHeight: pwActive ? 44 + 8 + pwSection.implicitHeight : 44
                                radius: 8
                                clip: true
                                color: model.inUse ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.15) : netHov.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05) : "transparent"
                                onPwActiveChanged: {
                                    if (pwActive) {
                                        inlinePwInput.text = "";
                                        Qt.callLater(() => {
                                            return inlinePwInput.forceActiveFocus();
                                        });
                                    }
                                }

                                HoverHandler {
                                    id: netHov
                                }

                                RowLayout {
                                    anchors.top: parent.top
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 12
                                    height: 44
                                    spacing: 10

                                    Image {
                                        width: 16
                                        height: 16
                                        Layout.alignment: Qt.AlignVCenter
                                        opacity: model.inUse ? 1 : 0.65
                                        source: Theme.iconsPath + "wifi-" + WifiState.signalToLevel(model.signal) + ".svg"
                                        sourceSize: Qt.size(16, 16)
                                        layer.enabled: true

                                        layer.effect: MultiEffect {
                                            colorization: 1
                                            colorizationColor: model.inUse ? Theme.success : Theme.text
                                        }

                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1

                                        Text {
                                            Layout.fillWidth: true
                                            text: model.ssid
                                            color: model.inUse ? Theme.success : Theme.text
                                            elide: Text.ElideRight

                                            font {
                                                pixelSize: 13
                                                bold: model.inUse
                                                family: Theme.fontFamily
                                            }

                                        }

                                        Text {
                                            visible: model.inUse
                                            text: WifiState.hasInternet ? I18n.t("config.wifi.connected", "Conectado") : I18n.t("config.wifi.connected_no_internet", "Conectado sin internet")
                                            color: WifiState.hasInternet ? Theme.muted : Theme.warning

                                            font {
                                                pixelSize: 10
                                                family: Theme.fontFamily
                                            }

                                        }

                                    }

                                    Image {
                                        visible: !root.isOpen(model.security)
                                        width: 12
                                        height: 12
                                        source: Theme.iconsPath + "lock.svg"
                                        sourceSize: Qt.size(12, 12)
                                        opacity: model.inUse ? 0.9 : 0.5
                                        layer.enabled: true

                                        layer.effect: MultiEffect {
                                            colorization: 1
                                            colorizationColor: Theme.muted
                                        }

                                    }

                                }

                                MouseArea {
                                    anchors.top: parent.top
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    height: 44
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (root.connecting || root.verifying || model.inUse || netItem.pwActive)
                                            return ;

                                        root.connectTarget = model.ssid;
                                        root.connectError = "";
                                        root.connectSuccess = "";
                                        if (root.isOpen(model.security) || root.isSaved(model.ssid)) {
                                            root.needsPassword = false;
                                            root.tryConnect(model.ssid, "");
                                        } else {
                                            root.needsPassword = true;
                                        }
                                    }
                                }

                                // Password inline expansion
                                ColumnLayout {
                                    id: pwSection

                                    anchors.top: parent.top
                                    anchors.topMargin: 48
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 6
                                    enabled: netItem.pwActive
                                    opacity: netItem.pwActive ? 1 : 0

                                    Rectangle {
                                        Layout.fillWidth: true
                                        implicitHeight: 32
                                        radius: 6
                                        clip: true
                                        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.12), 0.95)
                                        border.color: inlinePwInput.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.8) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.3)
                                        border.width: 1

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            anchors.left: parent.left
                                            anchors.leftMargin: 10
                                            visible: inlinePwInput.text === ""
                                            text: I18n.t("config.wifi.enter_password", "Ingresá la contraseña…")
                                            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)

                                            font {
                                                pixelSize: 12
                                                family: Theme.fontFamily
                                            }

                                        }

                                        TextInput {
                                            MouseArea {
                                                anchors.fill: parent
                                                acceptedButtons: Qt.RightButton
                                                onClicked: (mouse) => {
                                                    if (mouse.button === Qt.RightButton) {
                                                        sharedContextMenu.open(parent)
                                                    }
                                                }
                                            }
                                            id: inlinePwInput

                                            anchors.verticalCenter: parent.verticalCenter
                                            anchors.left: parent.left
                                            anchors.leftMargin: 10
                                            anchors.right: parent.right
                                            anchors.rightMargin: 10
                                            echoMode: TextInput.Password
                                            color: Theme.text
                                            selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.5)
                                            selectedTextColor: Theme.text
                                            clip: true
                                            Keys.onReturnPressed: {
                                                if (text.length > 0) {
                                                    root.tryConnect(root.connectTarget, text);
                                                    root.needsPassword = false;
                                                }
                                            }
                                            Keys.onEscapePressed: {
                                                root.needsPassword = false;
                                                root.connectTarget = "";
                                            }

                                            font {
                                                pixelSize: 12
                                                family: Theme.fontFamily
                                            }

                                            cursorDelegate: Component {
                                                Rectangle {
                                                    width: 3
                                                    radius: 1.5
                                                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                                }

                                            }

                                        }

                                        Behavior on border.color {
                                            enabled: !GamemodeService.gamemodeActive

                                            ColorAnimation {
                                                duration: 150
                                            }

                                        }

                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Rectangle {
                                            Layout.fillWidth: true
                                            implicitHeight: 28
                                            radius: 6
                                            color: inlineCancelHov.containsMouse ? Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.28) : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.14)

                                            Text {
                                                anchors.centerIn: parent
                                                text: I18n.t("config.wifi.cancel", "Cancelar")
                                                color: Theme.text

                                                font {
                                                    pixelSize: 11
                                                    family: Theme.fontFamily
                                                }

                                            }

                                            HoverHandler {
                                                id: inlineCancelHov
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    root.needsPassword = false;
                                                    root.connectTarget = "";
                                                }
                                            }

                                            Behavior on color {
                                                enabled: !GamemodeService.gamemodeActive

                                                ColorAnimation {
                                                    duration: 120
                                                }

                                            }

                                        }

                                        Rectangle {
                                            Layout.fillWidth: true
                                            implicitHeight: 28
                                            radius: 6
                                            color: inlineConnectHov.containsMouse ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.55) : Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.28)

                                            Text {
                                                anchors.centerIn: parent
                                                text: I18n.t("config.wifi.connect", "Conectar")
                                                color: Theme.success

                                                font {
                                                    pixelSize: 11
                                                    bold: true
                                                    family: Theme.fontFamily
                                                }

                                            }

                                            HoverHandler {
                                                id: inlineConnectHov
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    if (inlinePwInput.text.length > 0) {
                                                        root.tryConnect(root.connectTarget, inlinePwInput.text);
                                                        root.needsPassword = false;
                                                    }
                                                }
                                            }

                                            Behavior on color {
                                                enabled: !GamemodeService.gamemodeActive

                                                ColorAnimation {
                                                    duration: 120
                                                }

                                            }

                                        }

                                    }

                                    Behavior on opacity {
                                        enabled: !GamemodeService.gamemodeActive

                                        NumberAnimation {
                                            duration: 150
                                        }

                                    }

                                }

                                Behavior on implicitHeight {
                                    enabled: !GamemodeService.gamemodeActive

                                    NumberAnimation {
                                        duration: 200
                                        easing.type: Easing.OutCubic
                                    }

                                }

                                Behavior on color {
                                    enabled: !GamemodeService.gamemodeActive

                                    ColorAnimation {
                                        duration: 100
                                    }

                                }

                            }

                        }

                    }

                }

            }

            // ── Bento Card 3: Saved Networks ─────────────────────────────────
            Rectangle {
                visible: savedModel.count > 0
                Layout.fillWidth: true
                implicitHeight: card3Col.implicitHeight + 24
                radius: 12
                color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.03), 1)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                border.width: 1

                ColumnLayout {
                    id: card3Col

                    spacing: 10

                    anchors {
                        fill: parent
                        margins: 12
                    }

                    // Card Title / Header
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Image {
                            width: 16
                            height: 16
                            source: Theme.iconsPath + "folder.svg"
                            sourceSize: Qt.size(16, 16)
                            layer.enabled: true

                            layer.effect: MultiEffect {
                                colorization: 1
                                colorizationColor: Theme.accent
                            }

                        }

                        Text {
                            text: I18n.t("config.wifi.saved_networks", "Redes guardadas")
                            color: Theme.text

                            font {
                                pixelSize: 13
                                bold: true
                                family: Theme.fontFamily
                            }

                        }

                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Repeater {
                            model: savedModel

                            delegate: Rectangle {
                                id: savedItem

                                Layout.fillWidth: true
                                implicitHeight: 40
                                radius: 8
                                color: model.isActive ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.12) : svHov.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05) : "transparent"

                                HoverHandler {
                                    id: svHov
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 8
                                    spacing: 10

                                    Image {
                                        width: 14
                                        height: 14
                                        Layout.alignment: Qt.AlignVCenter
                                        source: Theme.iconsPath + "wifi-3.svg"
                                        sourceSize: Qt.size(14, 14)
                                        layer.enabled: true

                                        layer.effect: MultiEffect {
                                            colorization: 1
                                            colorizationColor: model.isActive ? Theme.success : Theme.muted
                                        }

                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: model.name
                                        color: model.isActive ? Theme.success : Theme.text
                                        elide: Text.ElideRight

                                        font {
                                            pixelSize: 12
                                            bold: model.isActive
                                            family: Theme.fontFamily
                                        }

                                    }

                                    Rectangle {
                                        visible: !model.isActive
                                        Layout.alignment: Qt.AlignVCenter
                                        implicitWidth: connLbl.implicitWidth + 14
                                        implicitHeight: 24
                                        radius: 6
                                        color: connSvHov.containsMouse ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.35) : Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.18)

                                        HoverHandler {
                                            id: connSvHov
                                        }

                                        Text {
                                            id: connLbl

                                            anchors.centerIn: parent
                                            text: I18n.t("config.wifi.connect", "Conectar")
                                            color: Theme.success

                                            font {
                                                pixelSize: 10
                                                bold: true
                                                family: Theme.fontFamily
                                            }

                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.connectSaved(model.name)
                                        }

                                        Behavior on color {
                                            enabled: !GamemodeService.gamemodeActive

                                            ColorAnimation {
                                                duration: 100
                                            }

                                        }

                                    }

                                    Rectangle {
                                        Layout.alignment: Qt.AlignVCenter
                                        implicitWidth: fgLbl.implicitWidth + 14
                                        implicitHeight: 24
                                        radius: 6
                                        color: fgHov.containsMouse ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.32) : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.14)

                                        HoverHandler {
                                            id: fgHov
                                        }

                                        Text {
                                            id: fgLbl

                                            anchors.centerIn: parent
                                            text: I18n.t("config.wifi.forget", "Olvidar")
                                            color: fgHov.containsMouse ? Theme.warning : Theme.muted

                                            font {
                                                pixelSize: 10
                                                bold: true
                                                family: Theme.fontFamily
                                            }

                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.forgetSaved(model.name)
                                        }

                                        Behavior on color {
                                            enabled: !GamemodeService.gamemodeActive

                                            ColorAnimation {
                                                duration: 100
                                            }

                                        }

                                    }

                                }

                                Behavior on color {
                                    enabled: !GamemodeService.gamemodeActive

                                    ColorAnimation {
                                        duration: 100
                                    }

                                }

                            }

                        }

                    }

                }

            }

            // ── Bento Card 4: Hotspot (AP) ───────────────────────────────────
            Rectangle {
                visible: root.hotspotIface !== ""
                Layout.fillWidth: true
                implicitHeight: card4Col.implicitHeight + 24
                radius: 12
                color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.03), 1)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                border.width: 1

                ColumnLayout {
                    id: card4Col

                    spacing: 12

                    anchors {
                        fill: parent
                        margins: 12
                    }

                    // Card Title / Header
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Image {
                            width: 16
                            height: 16
                            source: Theme.iconsPath + "wifi-3.svg"
                            sourceSize: Qt.size(16, 16)
                            layer.enabled: true

                            layer.effect: MultiEffect {
                                colorization: 1
                                colorizationColor: root.hotspotActive ? Theme.success : Theme.muted
                            }

                        }

                        Text {
                            text: I18n.t("config.wifi.hotspot_title", "Zona WiFi (Hotspot)")
                            color: Theme.text

                            font {
                                pixelSize: 13
                                bold: true
                                family: Theme.fontFamily
                            }

                        }

                    }

                    // Toggle Switch row
                    FormRow {
                        title: I18n.t("config.wifi.share_hotspot", "Compartir conexión")
                        comment: root.hotspotActive ? I18n.t("config.wifi.hotspot_active", "Activo · SSID: {ssid}").replace("{ssid}", root.hotspotSsid) : I18n.t("config.wifi.hotspot_inactive", "Activar AP en {iface} (desconecta WiFi cliente)").replace("{iface}", root.hotspotIface)
                        active: !hotspotToggleProc.running

                        FormSwitch {
                            checked: root.hotspotActive
                            enabled: !hotspotToggleProc.running
                            onToggled: root.toggleHotspot()
                        }

                    }

                    // Editable Fields (if not active)
                    ColumnLayout {
                        visible: !root.hotspotActive
                        Layout.fillWidth: true
                        spacing: 8

                        // SSID input
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: "SSID"
                                color: Theme.muted
                                Layout.preferredWidth: 60

                                font {
                                    pixelSize: 11
                                    family: Theme.fontFamily
                                }

                            }

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 28
                                radius: 6
                                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.08), 0.95)
                                border.color: hsSsidIn.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                                border.width: 1

                                TextInput {
                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.RightButton
                                        onClicked: (mouse) => {
                                            if (mouse.button === Qt.RightButton) {
                                                sharedContextMenu.open(parent)
                                            }
                                        }
                                    }
                                    id: hsSsidIn

                                    selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                                    selectedTextColor: Theme.text
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: Theme.text
                                    clip: true
                                    Component.onCompleted: text = ConfigAppState.hotspotEditSsid
                                    onTextChanged: ConfigAppState.hotspotEditSsid = text

                                    font {
                                        pixelSize: 12
                                        family: Theme.fontFamily
                                    }

                                    cursorDelegate: Component {
                                        Rectangle {
                                            width: 3
                                            radius: 1.5
                                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                        }

                                    }

                                }

                                Text {
                                    visible: hsSsidIn.text === ""
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                    anchors.leftMargin: 10
                                    text: "Quickshell-Hotspot"
                                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)

                                    font {
                                        pixelSize: 12
                                        family: Theme.fontFamily
                                    }

                                }

                            }

                        }

                        // Password input with encryption logic
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: I18n.t("config.wifi.password_label", "Contraseña:")
                                color: Theme.muted
                                Layout.preferredWidth: 60

                                font {
                                    pixelSize: 11
                                    family: Theme.fontFamily
                                }

                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4

                                Rectangle {
                                    id: hsPassWrapper

                                    property bool showPassword: false

                                    Layout.fillWidth: true
                                    implicitHeight: 28
                                    radius: 6
                                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.08), 0.95)
                                    border.color: hsPassIn.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                                    border.width: 1

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 6
                                        spacing: 6

                                        TextInput {
                                            MouseArea {
                                                anchors.fill: parent
                                                acceptedButtons: Qt.RightButton
                                                onClicked: (mouse) => {
                                                    if (mouse.button === Qt.RightButton) {
                                                        sharedContextMenu.open(parent)
                                                    }
                                                }
                                            }
                                            id: hsPassIn

                                            selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                                            selectedTextColor: Theme.text
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            verticalAlignment: TextInput.AlignVCenter
                                            color: Theme.text
                                            echoMode: hsPassWrapper.showPassword ? TextInput.Normal : TextInput.Password
                                            clip: true
                                            Component.onCompleted: text = ConfigAppState.hotspotEditPass
                                            onTextChanged: ConfigAppState.hotspotEditPass = text

                                            font {
                                                family: hsPassWrapper.showPassword ? Theme.fontFamily : Theme.fontFamilyMonospace
                                                pixelSize: 12
                                            }

                                            cursorDelegate: Component {
                                                Rectangle {
                                                    width: 3
                                                    radius: 1.5
                                                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                                }

                                            }

                                        }

                                        Text {
                                            visible: hsPassIn.text === ""
                                            anchors.verticalCenter: hsPassIn.verticalCenter
                                            anchors.left: hsPassIn.left
                                            text: I18n.t("config.wifi.autogenerated_pass", "Auto-generada si está vacía")
                                            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)

                                            font {
                                                pixelSize: 12
                                                family: Theme.fontFamily
                                            }

                                        }

                                        Rectangle {
                                            implicitWidth: hsTglLbl.implicitWidth + 10
                                            implicitHeight: 18
                                            radius: 4
                                            color: hsTglHov.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
                                            Layout.alignment: Qt.AlignVCenter

                                            HoverHandler {
                                                id: hsTglHov
                                            }

                                            Text {
                                                id: hsTglLbl

                                                anchors.centerIn: parent
                                                text: hsPassWrapper.showPassword ? I18n.t("config.wifi.hide", "Ocultar") : I18n.t("config.wifi.show", "Mostrar")
                                                color: Theme.accent

                                                font {
                                                    pixelSize: 9
                                                    bold: true
                                                    family: Theme.fontFamily
                                                }

                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: hsPassWrapper.showPassword = !hsPassWrapper.showPassword
                                            }

                                            Behavior on color {
                                                enabled: !GamemodeService.gamemodeActive

                                                ColorAnimation {
                                                    duration: 100
                                                }

                                            }

                                        }

                                    }

                                    Connections {
                                        function onHotspotEditPassChanged() {
                                            if (hsPassIn.text !== ConfigAppState.hotspotEditPass)
                                                hsPassIn.text = ConfigAppState.hotspotEditPass;

                                        }

                                        target: ConfigAppState
                                    }

                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 2
                                    spacing: 4

                                    Image {
                                        source: Theme.iconsPath + (ConfigIO.secretToolAvailable ? "shield-lock.svg" : "alert.svg")
                                        sourceSize: Qt.size(12, 12)
                                        Layout.alignment: Qt.AlignVCenter
                                        layer.enabled: true

                                        layer.effect: MultiEffect {
                                            colorization: 1
                                            colorizationColor: ConfigIO.secretToolAvailable ? Theme.success : Theme.warning
                                        }

                                    }

                                    Text {
                                        text: ConfigIO.secretToolAvailable ? I18n.t("config.password.stored_in_keyring", "Almacenada en el llavero del sistema") : I18n.t("config.password.stored_encrypted", "Cifrado local (instalar libsecret para mayor seguridad)")
                                        color: ConfigIO.secretToolAvailable ? Theme.success : Theme.warning
                                        Layout.fillWidth: true
                                        wrapMode: Text.WordWrap

                                        font {
                                            pixelSize: 10
                                            family: Theme.fontFamily
                                        }

                                    }

                                }

                            }

                        }

                    }

                    // Show active credentials (if AP active)
                    ColumnLayout {
                        visible: root.hotspotActive
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: "SSID: " + root.hotspotSsid
                            color: Theme.text

                            font {
                                pixelSize: 11
                                family: Theme.fontFamilyMonospace
                            }

                        }

                        Text {
                            text: I18n.t("config.wifi.password_label", "Contraseña:") + " " + root.hotspotPass
                            color: Theme.text

                            font {
                                pixelSize: 11
                                family: Theme.fontFamilyMonospace
                            }

                        }

                    }

                }

            }

            // ── Bento Card 5: WiFi Direct (P2P) ──────────────────────────────
            Rectangle {
                visible: root.p2pSupported
                Layout.fillWidth: true
                implicitHeight: card5Col.implicitHeight + 24
                radius: 12
                color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.03), 1)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                border.width: 1

                ColumnLayout {
                    id: card5Col

                    spacing: 10

                    anchors {
                        fill: parent
                        margins: 12
                    }

                    // Card Title / Header
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Image {
                            width: 16
                            height: 16
                            source: Theme.iconsPath + "wifi-3.svg"
                            sourceSize: Qt.size(16, 16)
                            layer.enabled: true

                            layer.effect: MultiEffect {
                                colorization: 1
                                colorizationColor: Theme.accent
                            }

                        }

                        Text {
                            text: I18n.t("config.wifi.p2p_title", "WiFi Direct (P2P)")
                            color: Theme.text

                            font {
                                pixelSize: 13
                                bold: true
                                family: Theme.fontFamily
                            }

                        }

                    }

                    Text {
                        text: I18n.t("config.wifi.p2p_warning", "Experimental — requiere wpa_supplicant con P2P y permisos.")
                        color: Theme.muted
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap

                        font {
                            pixelSize: 10
                            family: Theme.fontFamily
                        }

                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 30
                        radius: 6
                        color: p2pMa.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), 0.55) : p2pHov.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.32) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)

                        HoverHandler {
                            id: p2pHov
                        }

                        Text {
                            anchors.centerIn: parent
                            text: root.p2pScanning ? I18n.t("config.wifi.p2p_searching", "Buscando dispositivos…") : I18n.t("config.wifi.p2p_search", "Buscar dispositivos P2P")
                            color: Theme.accent

                            font {
                                pixelSize: 11
                                bold: true
                                family: Theme.fontFamily
                            }

                        }

                        MouseArea {
                            id: p2pMa

                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.p2pStartScan()
                        }

                        Behavior on color {
                            enabled: !GamemodeService.gamemodeActive

                            ColorAnimation {
                                duration: 80
                            }

                        }

                    }

                    Repeater {
                        model: p2pPeersModel

                        delegate: Text {
                            Layout.fillWidth: true
                            text: "• " + model.name + " (" + model.mac + ")"
                            color: Theme.text

                            font {
                                pixelSize: 11
                                family: Theme.fontFamilyMonospace
                            }

                        }

                    }

                    Text {
                        visible: !root.p2pScanning && p2pPeersModel.count === 0
                        text: I18n.t("config.wifi.p2p_none", "Sin dispositivos descubiertos.")
                        color: Theme.muted

                        font {
                            pixelSize: 10
                            family: Theme.fontFamily
                        }

                    }

                }

            }

            Item {
                implicitHeight: 8
            }

        }

        layer.effect: MultiEffect {
            blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
            blur: 0.65
            blurMax: HyprlandConfig.quickshellBlurMax
        }

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            visible: size < 1

            contentItem: Rectangle {
                implicitWidth: 4
                radius: 2
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
            }

        }

    }

    // ── Modal QR Overlay ─────────────────────────────────────────────────────
    Rectangle {
        anchors.fill: parent
        visible: root.qrVisible
        radius: 20
        z: 100
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.92)

        MouseArea {
            anchors.fill: parent
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 12

            Item {
                Layout.fillHeight: true
                Layout.preferredHeight: 8
            }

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
                text: WifiState.currentSsid
                color: Theme.accent
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight

                font {
                    pixelSize: 14
                    bold: true
                    family: Theme.fontFamily
                }

            }

            // QR Bento Container
            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 200
                implicitHeight: 200
                radius: 12
                color: Theme.text
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                border.width: 1

                Image {
                    anchors.fill: parent
                    anchors.margins: 10
                    source: root.qrSvgData !== "" ? "image://svg/" + root.qrSvgData : ""
                    fillMode: Image.PreserveAspectFit
                }

                Text {
                    visible: root.qrSvgData === ""
                    anchors.centerIn: parent
                    text: I18n.t("config.wifi.generating_qr", "Generando código…")
                    color: Theme.surface

                    font {
                        pixelSize: 12
                        family: Theme.fontFamily
                    }

                }

            }

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 8

                Text {
                    text: I18n.t("config.wifi.password_label", "Contraseña:")
                    color: Theme.muted

                    font {
                        pixelSize: 11
                        family: Theme.fontFamily
                    }

                }

                Item {
                    implicitWidth: pwText.implicitWidth
                    implicitHeight: pwText.implicitHeight
                    clip: true

                    Text {
                        id: pwText

                        text: root.qrShowPassword ? root.qrPassword : "••••••••"
                        color: Theme.text

                        font {
                            pixelSize: 12
                            bold: true
                            family: Theme.fontFamilyMonospace
                        }

                    }

                    Behavior on implicitWidth {
                        enabled: !GamemodeService.gamemodeActive

                        NumberAnimation {
                            duration: 200
                            easing.type: Easing.OutCubic
                        }

                    }

                }

                Rectangle {
                    implicitWidth: tglLbl.implicitWidth + 14
                    implicitHeight: 22
                    radius: 6
                    color: tglHov.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.32) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)

                    HoverHandler {
                        id: tglHov
                    }

                    Text {
                        id: tglLbl

                        anchors.centerIn: parent
                        text: root.qrShowPassword ? I18n.t("config.wifi.hide", "Ocultar") : I18n.t("config.wifi.show", "Mostrar")
                        color: Theme.accent

                        font {
                            pixelSize: 10
                            bold: true
                            family: Theme.fontFamily
                        }

                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.qrShowPassword = !root.qrShowPassword
                    }

                }

            }

            Item {
                Layout.fillHeight: true
            }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 140
                implicitHeight: 34
                radius: 10
                color: closeMa.pressed ? Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.45) : closeHov.containsMouse ? Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.32) : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.18)

                HoverHandler {
                    id: closeHov
                }

                Text {
                    anchors.centerIn: parent
                    text: I18n.t("config.wifi.close", "Cerrar")
                    color: Theme.text

                    font {
                        pixelSize: 12
                        bold: true
                        family: Theme.fontFamily
                    }

                }

                MouseArea {
                    id: closeMa

                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.qrVisible = false;
                        root.qrShowPassword = false;
                    }
                }

            }

        }

    }

    // ── Local Components ──────────────────────────────────────────────────
    component SectionLabel: ColumnLayout {
        id: secLbl

        property string label: ""

        Layout.fillWidth: true
        spacing: 0

        Item {
            Layout.fillWidth: true
            height: 8
        }

        Text {
            text: secLbl.label
            color: Theme.accent

            font {
                pixelSize: 11
                bold: true
                family: Theme.fontFamily
                capitalization: Font.AllUppercase
                letterSpacing: 1.2
            }

        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        }

        Item {
            Layout.fillWidth: true
            height: 4
        }

    }

    component FormRow: Rectangle {
        id: row

        property string title: ""
        property string comment: ""
        property bool active: true
        default property alias content: rowContent.data

        Layout.fillWidth: true
        implicitHeight: comment !== "" ? 54 : 44
        radius: 8
        color: "transparent"
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
        border.width: 1
        opacity: active ? 1 : 0.45

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 10

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    text: row.title
                    color: Theme.text

                    font {
                        pixelSize: 13
                        family: Theme.fontFamily
                    }

                }

                Text {
                    visible: row.comment !== ""
                    text: row.comment
                    color: Theme.muted
                    elide: Text.ElideRight
                    Layout.fillWidth: true

                    font {
                        pixelSize: 11
                        family: Theme.fontFamily
                    }

                }

            }

            RowLayout {
                id: rowContent

                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                spacing: 8
            }

        }

    }

    component FormSwitch: Rectangle {
        id: sw

        property bool checked: false
        property bool enabled: true

        signal toggled()

        width: 38
        height: 20
        radius: 10
        color: sw.checked ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.75) : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.4)

        Rectangle {
            width: 14
            height: 14
            radius: 7
            color: Theme.text
            anchors.verticalCenter: parent.verticalCenter
            x: sw.checked ? parent.width - width - 3 : 3

            Behavior on x {
                enabled: !GamemodeService.gamemodeActive

                NumberAnimation {
                    duration: 200
                    easing.type: Easing.OutCubic
                }

            }

        }

        MouseArea {
            anchors.fill: parent
            cursorShape: sw.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            enabled: sw.enabled
            onClicked: sw.toggled()
        }

        Behavior on color {
            enabled: !GamemodeService.gamemodeActive

            ColorAnimation {
                duration: 200
            }

        }

    }


    ContextMenu {
        id: sharedContextMenu
    }
}
