// WifiManager.qml — gestión completa de WiFi para la Config App.
// Lógica de conexión, escaneo, redes guardadas, compartir QR, Hotspot y WiFi Direct.
// Rediseñado con elementos sueltos (sin tarjetas/cuadrados de fondo) y sin elementos repetitivos.

import "."

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Widgets
import CripertoShell 1.0

Item {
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

    // Radio WiFi
    property bool wifiEnabled: WifiState.wifiEnabled
    readonly property bool wifiAvailable: WifiState.wifiAvailable

    // Estado de lista
    property bool listing: false
    property bool firstLoad: true
    property bool rescanning: false
    property bool manualRescan: false
    property var listBuffer: []
    property var savedConnections: ({})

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
    property var _profilesBuffer: []
    property bool _pendingProfileRefresh: false
    property string activeWifiUuid: ""
    property string activeWifiDevice: ""

    // ──────────────────────────────────────────────────────────────────────────
    // FUNCIONES DE CONTROL
    // ──────────────────────────────────────────────────────────────────────────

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
        if (!name || forgetProc.running) return;
        forgetProc.targetName = name;
        forgetProc.command = ["env", "LC_ALL=C", "nmcli", "connection", "delete", String(name)];
        forgetProc.running = true;
    }

    function disconnectActive() {
        if (!WifiState.isConnected || WifiState.currentSsid === "") return;
        Quickshell.execDetached(["env", "LC_ALL=C", "nmcli", "connection", "down", String(WifiState.currentSsid)]);
        root.showStatus(I18n.t("config.wifi.disconnected", "Desconectado."), true);
        Qt.callLater(() => {
            savedListProc.running = true;
        });
    }

    function connectSaved(name) {
        if (!name || connectSavedProc.running) return;
        connectSavedProc.command = ["env", "LC_ALL=C", "nmcli", "connection", "up", String(name)];
        connectSavedProc.running = true;
    }

    function openQrShare() {
        if (!WifiState.isConnected || WifiState.currentSsid === "") return;
        root.qrSvgData = "";
        root.qrPassword = "";
        root.qrVisible = true;
        pskProc.environment = { "WSSID": String(WifiState.currentSsid) };
        pskProc.command = ["/bin/sh", "-c", 'LC_ALL=C nmcli -s -t -g 802-11-wireless-security.psk connection show id "$WSSID" 2>/dev/null'];
        pskProc.running = true;
    }

    function toggleHotspot() {
        if (hotspotToggleProc.running) return;

        if (root.hotspotActive) {
            hotspotToggleProc.environment = { "WSSID": String(root.hotspotSsid) };
            hotspotToggleProc.command = ["/bin/sh", "-c", 'LC_ALL=C nmcli connection down "$WSSID" 2>&1 || LC_ALL=C nmcli connection down Hotspot 2>&1'];
        } else {
            if (root.hotspotIface === "") return;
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
        for (var i = 0; i < 12; i++) s += chars[Math.floor(Math.random() * 16)];
        return s;
    }

    function p2pStartScan() {
        if (root.p2pScanning || root.hotspotIface === "") return;
        root.p2pScanning = true;
        p2pScanProc.environment = { "WIFACE": String(root.hotspotIface) };
        p2pScanProc.command = ["/bin/sh", "-c", 'wpa_cli -i "$WIFACE" p2p_find 15 2>&1 >/dev/null; sleep 1'];
        p2pPeersProc.environment = { "WIFACE": String(root.hotspotIface) };
        p2pPeersProc.command = ["/bin/sh", "-c", 'wpa_cli -i "$WIFACE" p2p_peers 2>/dev/null'];
        p2pScanProc.running = true;
    }

    function parseList() {
        var seen = ({});
        wifiModel.clear();
        for (var i = 0; i < listBuffer.length; i++) {
            var line = listBuffer[i];
            var parts = line.split(":");
            if (parts.length < 4) continue;

            var inUse = (parts[0] === "*");
            var security = parts[parts.length - 1].trim();
            var signal = parseInt(parts[parts.length - 2], 10);
            var ssid = parts.slice(1, parts.length - 2).join(":");
            if (ssid === "" || isNaN(signal)) continue;

            // Sincronizar estado si detectamos la red activa
            if (inUse && ssid !== "") {
                WifiState.isConnected = true;
                WifiState.currentSsid = ssid;
            }

            // FILTRADO ESTRICTO: no mostrar la red activa en disponibles para evitar duplicación
            if (inUse || (WifiState.isConnected && ssid === WifiState.currentSsid)) {
                continue;
            }

            if (seen[ssid]) continue;
            seen[ssid] = true;

            wifiModel.append({
                "ssid": ssid,
                "signal": signal,
                "security": security,
                "inUse": false,
                "isSaved": root.isSaved(ssid)
            });
        }
    }

    function isOpen(security) {
        var s = (security || "").toLowerCase();
        return s === "--" || s === "" || s === "none";
    }

    function isSaved(ssid) {
        return root.savedConnections && root.savedConnections[ssid] === true;
    }

    function tryConnect(ssid, password) {
        var env = { "WSSID": String(ssid) };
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
        if (!root.wifiAvailable) return Theme.iconsPath + "ethernet.svg";
        if (!root.wifiEnabled || !WifiState.isConnected) return Theme.iconsPath + "wifi-off.svg";
        if (WifiState.signalLevel === 1) return Theme.iconsPath + "wifi-1.svg";
        if (WifiState.signalLevel === 2) return Theme.iconsPath + "wifi-2.svg";
        return Theme.iconsPath + "wifi-3.svg";
    }

    function _syncWifiHardwareState() {
        if (root.wifiAvailable) {
            savedListProc.running = true;
            hotspotStatusProc.running = true;
            p2pProbeProc.running = true;
            if (root.wifiEnabled) {
                rescanProc.running = true;
            }
        } else {
            listProc.running = false;
            rescanProc.running = false;
            hotspotStatusProc.running = false;
            p2pProbeProc.running = false;
            p2pScanProc.running = false;
            p2pPeersProc.running = false;
            rescanDelayTimer.stop();
            wifiModel.clear();
            savedModel.clear();
            p2pPeersModel.clear();
            root.savedConnections = ({});
            root.activeWifiUuid = "";
            root.activeWifiDevice = "";
            root.hotspotIface = "";
            root.hotspotActive = false;
            root.p2pSupported = false;
            root.listing = false;
            root.rescanning = false;
            root.p2pScanning = false;
        }
    }

    onWifiAvailableChanged: _syncWifiHardwareState()

    function _consumeAutoSelect() {
        var ssid = ConfigAppState.wifiAutoSelectSsid;
        if (ssid === "") return;
        root.connectTarget = ssid;
        if (ConfigAppState.wifiAutoOpenPassword) root.needsPassword = true;
        ConfigAppState.wifiAutoSelectSsid = "";
        ConfigAppState.wifiAutoOpenPassword = false;
    }

    Component.onCompleted: {
        savedListProc.running = true;
        _syncWifiHardwareState();
        _consumeAutoSelect();
    }

    Component.onDestruction: {
        profileRefreshTimer.stop();
        rescanDelayTimer.stop();
        connectTimeoutTimer.stop();
        verifyTimer.stop();
        verifyTimeoutTimer.stop();
        successClearTimer.stop();
        listProc.running = false;
        rescanProc.running = false;
        connectProc.running = false;
        verifyProc.running = false;
        savedListProc.running = false;
        forgetProc.running = false;
        connectSavedProc.running = false;
        qrProc.running = false;
        pskProc.running = false;
        hotspotStatusProc.running = false;
        hotspotToggleProc.running = false;
        p2pProbeProc.running = false;
        p2pScanProc.running = false;
        p2pPeersProc.running = false;
    }

    // ──────────────────────────────────────────────────────────────────────────
    // MODELOS Y PROCESOS DE DATOS
    // ──────────────────────────────────────────────────────────────────────────

    ListModel { id: wifiModel }
    ListModel { id: savedModel }
    ListModel { id: wiredProfilesModel }
    ListModel { id: vpnProfilesModel }
    ListModel { id: p2pPeersModel }

    Process {
        id: listProc
        command: ["env", "LC_ALL=C.UTF-8", "nmcli", "-t", "-e", "no", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "dev", "wifi", "list", "--rescan", "no"]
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
                if (root.firstLoad) root.firstLoad = false;
            }
        }
        stdout: SplitParser {
            onRead: (line) => {
                if (line.trim() !== "") root.listBuffer.push(line);
            }
        }
    }

    Process {
        id: rescanProc
        command: ["env", "LC_ALL=C", "nmcli", "dev", "wifi", "rescan"]
        running: false
        onRunningChanged: {
            if (running) root.rescanning = true;
            else rescanDelayTimer.restart();
        }
    }

    Timer {
        id: rescanDelayTimer
        interval: 2000
        repeat: false
        onTriggered: {
            root.rescanning = false;
            if (root.wifiAvailable && root.wifiEnabled) {
                listProc.running = true;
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
                connectProc.environment = ({});
                if (root.connectTimedOut) {
                    root.connectTimedOut = false;
                    root.connectError = I18n.t("config.wifi.connect_timeout", "Tiempo de espera agotado al conectar");
                    return;
                }
                var out = root.connectOutput.toLowerCase();
                if (out.indexOf("successfully") !== -1 || out.indexOf("activated") !== -1) {
                    root.connectSuccess = I18n.t("config.wifi.connected_to", "✓  Conectado a \"{ssid}\"").replace("{ssid}", root.connectTarget);
                    root.needsPassword = false;
                    successClearTimer.restart();
                    Qt.callLater(() => {
                        profileRefreshTimer.restart();
                    });
                } else {
                    root.verifying = true;
                    verifyTimer.restart();
                }
            }
        }
        stdout: SplitParser {
            onRead: (line) => { root.connectOutput += line + "\n"; }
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
        command: ["env", "LC_ALL=C.UTF-8", "nmcli", "-t", "-e", "no", "-f", "IN-USE,SSID", "dev", "wifi", "list", "--rescan", "no"]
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
                    return;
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
                    root.connectSuccess = I18n.t("config.wifi.connected_to", "✓  Conectado a \"{ssid}\"").replace("{ssid}", target);
                    root.connectError = "";
                    root.needsPassword = false;
                    successClearTimer.restart();
                    Qt.callLater(() => {
                        profileRefreshTimer.restart();
                    });
                } else {
                    root.connectError = I18n.t("config.wifi.connect_wrong_pw", "No se pudo conectar. Verificá la contraseña.");
                }
            }
        }
        stdout: SplitParser {
            onRead: (line) => { root.verifyOutput += line + "\n"; }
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

    Timer {
        id: profileRefreshTimer
        interval: 150
        repeat: false
        onTriggered: {
            if (savedListProc.running) {
                root._pendingProfileRefresh = true;
            } else {
                savedListProc.running = true;
            }
        }
    }

    // Lista unificada de perfiles (WiFi guardados + Ethernet cableados + VPNs WireGuard/OpenVPN)
    Process {
        id: savedListProc
        command: ["env", "LC_ALL=C.UTF-8", "nmcli", "-t", "-e", "no", "-f", "UUID,TYPE,STATE,DEVICE,NAME", "connection", "show"]
        running: false
        onRunningChanged: {
            if (running) {
                root._profilesBuffer = [];
            } else {
                var savedMap = {};
                var wifiList = [];
                var wiredList = [];
                var vpnList = [];
                var foundWifiUuid = "";
                var foundWifiDev = "";

                for (var i = 0; i < root._profilesBuffer.length; i++) {
                    var parts = root._profilesBuffer[i].split(":");
                    if (parts.length < 5) continue;
                    var uuid = parts[0].trim();
                    var type = parts[1].trim();
                    var state = parts[2].trim();
                    var device = parts[3].trim();
                    var name = parts.slice(4).join(":").trim();
                    if (uuid === "" || name === "") continue;
                    var isActive = (state === "activated");

                    if (type === "802-11-wireless") {
                        savedMap[name] = true;
                        if (isActive && (!WifiState.isConnected || WifiState.currentSsid === name || foundWifiUuid === "")) {
                            foundWifiUuid = uuid;
                            foundWifiDev = device;
                        }
                        if (!(WifiState.isConnected && WifiState.currentSsid === name)) {
                            wifiList.push({ "name": name, "uuid": uuid, "isActive": isActive });
                        }
                    } else if (type === "802-3-ethernet") {
                        wiredList.push({ "name": name, "uuid": uuid, "device": device, "isActive": isActive });
                    } else if (type === "vpn" || type === "wireguard") {
                        vpnList.push({ "name": name, "uuid": uuid, "vpnType": type, "device": device, "isActive": isActive });
                    }
                }

                savedModel.clear();
                for (var w = 0; w < wifiList.length; w++) savedModel.append(wifiList[w]);

                wiredProfilesModel.clear();
                for (var e = 0; e < wiredList.length; e++) wiredProfilesModel.append(wiredList[e]);

                vpnProfilesModel.clear();
                for (var v = 0; v < vpnList.length; v++) vpnProfilesModel.append(vpnList[v]);

                root.savedConnections = savedMap;
                root.activeWifiUuid = foundWifiUuid;
                root.activeWifiDevice = foundWifiDev;

                if (root.wifiAvailable && root.wifiEnabled) {
                    listProc.running = true;
                }
                if (root._pendingProfileRefresh) {
                    root._pendingProfileRefresh = false;
                    profileRefreshTimer.restart();
                }
            }
        }
        stdout: SplitParser {
            onRead: (line) => {
                var trimmed = line.trim();
                if (trimmed !== "") root._profilesBuffer.push(trimmed);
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
                if (WifiState.currentSsid === forgetProc.targetName) {
                    WifiState.isConnected = false;
                    WifiState.currentSsid = "";
                }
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
                savedListProc.running = true;
            });
        }
        stdout: SplitParser {
            onRead: (line) => { forgetProc.out += line + "\n"; }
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
                savedListProc.running = true;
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
            onStreamFinished: { root.qrSvgData = text; }
        }
    }

    Process {
        id: pskProc
        command: ["/bin/sh", "-c", "echo"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                root.qrPassword = text.trim();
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
                    if (l.indexOf("IFACE:") === 0) {
                        root.hotspotIface = l.substring(6).trim();
                    } else if (l.indexOf("HOTSPOT:") === 0) {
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
            onRead: (line) => { hotspotStatusProc.buf += line + "\n"; }
        }
    }

    Process {
        id: hotspotToggleProc
        command: ["/bin/sh", "-c", "echo"]
        running: false
        onExited: (code, status) => {
            hotspotToggleProc.environment = ({});
            Qt.callLater(() => { hotspotStatusProc.running = true; });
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
            if (running) out = "";
            else root.p2pSupported = (out === "YES");
        }
        stdout: SplitParser {
            onRead: (line) => { p2pProbeProc.out = line.trim(); }
        }
    }

    Process {
        id: p2pScanProc
        command: ["/bin/sh", "-c", "echo"]
        running: false
        onExited: (code, status) => {
            root.p2pScanning = false;
            if (code === 0) p2pPeersProc.running = true;
            else root.showStatus(I18n.t("config.wifi.p2p_error", "WiFi Direct: falló el escaneo (requiere permisos)."), false);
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
                    if (/^[0-9A-Fa-f:]{17}$/.test(mac)) {
                        p2pPeersModel.append({ "mac": mac, "name": mac });
                    }
                }
            }
        }
        stdout: SplitParser {
            onRead: (line) => { p2pPeersProc.buf += line + "\n"; }
        }
    }

    Connections {
        function onWifiAutoSelectSsidChanged() { root._consumeAutoSelect(); }
        target: ConfigAppState
    }

    Connections {
        target: WifiState
        function onCurrentSsidChanged() {
            if (root.wifiAvailable) {
                root.parseList();
                profileRefreshTimer.restart();
            }
        }
        function onEthernetConnectedChanged() { profileRefreshTimer.restart(); }
        function onEthernetStateChanged() { profileRefreshTimer.restart(); }
        function onEthernetConnectionChanged() { profileRefreshTimer.restart(); }
    }

    // ──────────────────────────────────────────────────────────────────────────
    // INTERFAZ GRÁFICA (ELEMENTOS SUELTOS: SIN TARJETAS/CUADRADOS DE FONDO)
    // ──────────────────────────────────────────────────────────────────────────

    Flickable {
        anchors.fill: parent
        contentHeight: mainCol.implicitHeight + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        layer.enabled: (root.qrVisible || ipDnsModal.isOpen) && !GamemodeService.gamemodeActive

        ScrollBar.vertical: CustomScrollBar { id: vbar }

        ColumnLayout {
            id: mainCol
            x: 10
            width: parent.width - 20 - vbar.reservedSpace
            spacing: 10

            // ── Encabezado Principal ───────────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 6
                spacing: 4

                Text {
                    text: root.wifiAvailable
                        ? I18n.t("config.wifi.title", "WiFi")
                        : I18n.t("config.modules.ethernet", "Ethernet")
                    color: Theme.text
                    font.pixelSize: 22
                    font.bold: true
                    font.family: Theme.fontFamilyDisplay
                }

                Text {
                    text: root.wifiAvailable
                        ? I18n.t("config.wifi.subtitle", "Gestión de redes inalámbricas")
                        : (WifiState.ethernetAvailable
                            ? (I18n.t("config.wifi.eth_section", "Ethernet")
                                + (WifiState.ethernetDevice !== "" ? " • " + WifiState.ethernetDevice : ""))
                            : I18n.t("config.wifi.eth_no_hardware", "No se detectó adaptador Wi-Fi ni interfaz Ethernet"))
                    color: Theme.muted
                    font.pixelSize: 11
                    font.family: Theme.fontFamily
                }
            }

            // ── Notificación de Estado / Conexión (Toast inline) ───────────
            Rectangle {
                visible: root.connectSuccess !== "" || root.connectError !== ""
                Layout.fillWidth: true
                implicitHeight: 34
                radius: 8
                color: root.connectSuccess !== ""
                    ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.12)
                    : Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.12)
                border.color: root.connectSuccess !== ""
                    ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.30)
                    : Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.30)
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 8

                    Image {
                        width: 14
                        height: 14
                        sourceSize: Qt.size(14, 14)
                        source: Theme.iconsPath + (root.connectSuccess !== "" ? "check.svg" : "alert.svg")
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: root.connectSuccess !== "" ? Theme.success : Theme.warning
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.connectSuccess !== ""
                            ? (root.connectSuccess.indexOf("✓") === 0 ? root.connectSuccess : "✓  " + root.connectSuccess)
                            : "✗  " + root.connectError
                        color: root.connectSuccess !== "" ? Theme.success : Theme.warning
                        font.pixelSize: 11
                        font.bold: true
                        font.family: Theme.fontFamily
                        elide: Text.ElideRight
                    }
                }
            }

            // ══════════════════════════════════════════════════════════════════
            // SECCIÓN 1: RED WIFI ACTIVA / SWITCH WIFI MAESTRO (SUELTO)
            // ══════════════════════════════════════════════════════════════════

            RowLayout {
                visible: root.wifiAvailable
                Layout.fillWidth: true
                Layout.topMargin: 4
                Layout.bottomMargin: 6
                spacing: 10

                // Icono dinámico de red
                Image {
                    Layout.alignment: Qt.AlignVCenter
                    width: 20
                    height: 20
                    source: root.wifiHeaderIcon()
                    sourceSize: Qt.size(20, 20)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: (root.wifiEnabled && WifiState.isConnected) ? Theme.success : Theme.muted
                    }
                }

                // Título y estado
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        text: (root.wifiEnabled && WifiState.isConnected && WifiState.currentSsid !== "")
                            ? WifiState.currentSsid
                            : I18n.t("config.wifi.title", "WiFi")
                        color: Theme.text
                        elide: Text.ElideRight
                        font {
                            pixelSize: 13
                            bold: true
                            family: Theme.fontFamily
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: !root.wifiEnabled
                            ? I18n.t("config.wifi.disabled", "apagado")
                            : WifiState.isConnected
                                ? (WifiState.hasInternet
                                    ? I18n.t("config.wifi.connected", "Conectado")
                                    : I18n.t("config.wifi.connected_no_internet", "Conectado sin internet"))
                                : I18n.t("config.wifi.disconnected_hint", "Desconectado")
                        color: (root.wifiEnabled && WifiState.isConnected)
                            ? (WifiState.hasInternet ? Theme.success : Theme.warning)
                            : Theme.muted
                        elide: Text.ElideRight
                        font {
                            pixelSize: 11
                            family: Theme.fontFamily
                        }
                    }
                }

                // Botón Configurar IP / DNS (red WiFi activa)
                NetworkActionButton {
                    visible: root.wifiAvailable && root.wifiEnabled && WifiState.isConnected && root.activeWifiUuid !== ""
                    Layout.alignment: Qt.AlignVCenter
                    text: I18n.t("config.wifi.eth_config_ip_short", "IP / DNS")
                    iconSource: Theme.iconsPath + "settings.svg"
                    btnColor: Theme.accent
                    implicitHeight: 30
                    onClicked: ipDnsModal.openForProfile(
                        root.activeWifiUuid,
                        WifiState.currentSsid,
                        "802-11-wireless",
                        root.activeWifiDevice,
                        true
                    )
                }

                // Botón Compartir QR
                NetworkActionButton {
                    visible: root.wifiAvailable && root.wifiEnabled && WifiState.isConnected
                    Layout.alignment: Qt.AlignVCenter
                    text: I18n.t("config.wifi.share_title", "Compartir QR")
                    iconSource: Theme.iconsPath + "qr-code.svg"
                    btnColor: Theme.accent
                    implicitHeight: 30
                    onClicked: root.openQrShare()
                }

                // Botón Desconectar
                NetworkActionButton {
                    visible: root.wifiAvailable && root.wifiEnabled && WifiState.isConnected
                    Layout.alignment: Qt.AlignVCenter
                    text: I18n.t("config.wifi.disconnect", "Desconectar")
                    btnColor: Theme.muted
                    implicitHeight: 30
                    onClicked: root.disconnectActive()
                }

                // Botón Olvidar Red Activa
                NetworkActionButton {
                    visible: root.wifiAvailable && root.wifiEnabled && WifiState.isConnected
                    Layout.alignment: Qt.AlignVCenter
                    text: I18n.t("config.wifi.forget", "Olvidar")
                    btnColor: Theme.warning
                    implicitHeight: 30
                    onClicked: {
                        if (WifiState.currentSsid !== "") {
                            root.forgetSaved(WifiState.currentSsid);
                        }
                    }
                }

                // Switch Maestro de WiFi (a la derecha de Olvidar)
                NetworkSwitch {
                    visible: root.wifiAvailable
                    Layout.alignment: Qt.AlignVCenter
                    Layout.leftMargin: (root.wifiEnabled && WifiState.isConnected) ? 4 : 0
                    checked: root.wifiEnabled
                    enabled: root.wifiAvailable
                    onToggled: Networking.wifiEnabled = !Networking.wifiEnabled
                }
            }

            // Separador horizontal
            NetworkSeparator { visible: root.wifiAvailable && root.wifiEnabled }

            // ══════════════════════════════════════════════════════════════════
            // SECCIÓN 2: REDES DISPONIBLES (SUELTO)
            // ══════════════════════════════════════════════════════════════════
            ColumnLayout {
                visible: root.wifiAvailable && root.wifiEnabled
                Layout.fillWidth: true
                spacing: 6

                // Encabezado de sección
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Image {
                        width: 14
                        height: 14
                        source: Theme.iconsPath + "wifi-3.svg"
                        sourceSize: Qt.size(14, 14)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: Theme.muted
                        }
                    }

                    Text {
                        text: I18n.t("config.wifi.available_networks", "Redes disponibles").toUpperCase()
                        color: Theme.muted
                        font {
                            pixelSize: 10
                            bold: true
                            family: Theme.fontFamily
                            letterSpacing: 1.2
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Botón de Buscar Redes
                    Rectangle {
                        implicitWidth: scanRow.implicitWidth + 24
                        implicitHeight: 28
                        radius: 8
                        color: scanMa.pressed && !root.rescanning
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.15), 0.60)
                            : scanHov.hovered && !root.rescanning
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42)
                                : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                        scale: scanMa.pressed && !root.rescanning ? 0.94 : 1.0

                        Behavior on color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 80 }
                        }
                        Behavior on scale {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 80; easing.type: Easing.OutCubic }
                        }

                        HoverHandler { id: scanHov }

                        RowLayout {
                            id: scanRow
                            anchors.centerIn: parent
                            spacing: 5

                            Image {
                                id: scanIcon
                                width: 11
                                height: 11
                                sourceSize: Qt.size(11, 11)
                                source: Theme.iconsPath + "refresh.svg"
                                layer.enabled: true

                                NumberAnimation {
                                    target: scanIcon
                                    property: "rotation"
                                    from: 0
                                    to: 360
                                    duration: 900
                                    loops: (GamemodeService.gamemodeActive || !Theme.animationsEnabled) ? 0 : Animation.Infinite
                                    running: root.rescanning || root.listing
                                    onStopped: scanIcon.rotation = 0
                                }

                                layer.effect: MultiEffect {
                                    colorization: 1
                                    colorizationColor: Theme.accent
                                }
                            }

                            Text {
                                text: (root.rescanning || root.listing)
                                    ? I18n.t("config.wifi.searching", "Buscando…")
                                    : I18n.t("config.wifi.search", "Buscar redes")
                                color: Theme.accent
                                font {
                                    pixelSize: 10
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
                    }
                }

                // Estado de Conexión en progreso
                Text {
                    visible: root.connecting || root.verifying
                    Layout.fillWidth: true
                    text: root.verifying
                        ? I18n.t("config.wifi.verifying_connection", "Verificando conexión…")
                        : I18n.t("config.wifi.connecting_to", "Conectando a \"{ssid}\"…").replace("{ssid}", root.connectTarget)
                    color: Theme.warning
                    font {
                        pixelSize: 11
                        family: Theme.fontFamily
                        bold: true
                    }
                }

                // Lista vacía
                Text {
                    visible: !root.listing && wifiModel.count === 0
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    Layout.bottomMargin: 4
                    text: I18n.t("config.wifi.no_networks", "No se encontraron redes cercanas")
                    color: Theme.muted
                    font {
                        pixelSize: 11
                        family: Theme.fontFamily
                    }
                }

                // Lista de Redes (Sueltas, highlight sutil solo en hover)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Repeater {
                        model: wifiModel

                        delegate: Rectangle {
                            id: netItem
                            required property var model
                            readonly property bool pwActive: root.needsPassword && root.connectTarget === model.ssid

                            Layout.fillWidth: true
                            implicitHeight: pwActive ? 38 + pwSection.implicitHeight + 8 : 38
                            radius: 8
                            clip: true
                            color: netHov.hovered
                                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                                : "transparent"

                            onPwActiveChanged: {
                                if (pwActive) {
                                    inlinePwInput.text = "";
                                    Qt.callLater(() => { inlinePwInput.forceActiveFocus(); });
                                }
                            }

                            HoverHandler { id: netHov }

                            RowLayout {
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.leftMargin: 6
                                anchors.rightMargin: 8
                                height: 38
                                spacing: 10

                                Image {
                                    width: 16
                                    height: 16
                                    Layout.alignment: Qt.AlignVCenter
                                    opacity: 0.8
                                    source: Theme.iconsPath + "wifi-" + WifiState.signalToLevel(model.signal) + ".svg"
                                    sourceSize: Qt.size(16, 16)
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        colorization: 1
                                        colorizationColor: Theme.text
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: model.ssid
                                    color: Theme.text
                                    elide: Text.ElideRight
                                    font {
                                        pixelSize: 12
                                        family: Theme.fontFamily
                                    }
                                }

                                // Badge "Guardada" si la red ya está configurada
                                Rectangle {
                                    visible: !!model.isSaved
                                    implicitWidth: savedBadgeText.implicitWidth + 10
                                    implicitHeight: 18
                                    radius: 4
                                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
                                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                                    border.width: 1

                                    Text {
                                        id: savedBadgeText
                                        anchors.centerIn: parent
                                        text: I18n.t("config.wifi.saved_badge", "Guardada")
                                        color: Theme.accent
                                        font {
                                            pixelSize: 9
                                            bold: true
                                            family: Theme.fontFamily
                                        }
                                    }
                                }

                                // Icono candado para redes protegidas
                                Image {
                                    visible: !root.isOpen(model.security)
                                    width: 12
                                    height: 12
                                    source: Theme.iconsPath + "lock.svg"
                                    sourceSize: Qt.size(12, 12)
                                    opacity: 0.55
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
                                height: 38
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.connecting || root.verifying || netItem.pwActive) return;

                                    root.connectTarget = model.ssid;
                                    root.connectError = "";
                                    root.connectSuccess = "";
                                    if (root.isOpen(model.security) || model.isSaved) {
                                        root.needsPassword = false;
                                        root.tryConnect(model.ssid, "");
                                    } else {
                                        root.needsPassword = true;
                                    }
                                }
                            }

                            // Despliegue inline de contraseña (Plano y limpio)
                            ColumnLayout {
                                id: pwSection
                                anchors.top: parent.top
                                anchors.topMargin: 40
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.leftMargin: 6
                                anchors.rightMargin: 6
                                spacing: 8
                                enabled: netItem.pwActive
                                opacity: netItem.pwActive ? 1 : 0

                                // Campo de Contraseña
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 32
                                    radius: 6
                                    color: "transparent"
                                    border.color: inlinePwInput.activeFocus
                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.75)
                                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                                    border.width: 1

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 6
                                        spacing: 6

                                        TextInput {
                                            id: inlinePwInput
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            verticalAlignment: TextInput.AlignVCenter
                                            echoMode: showInlinePw ? TextInput.Normal : TextInput.Password
                                            property bool showInlinePw: false
                                            color: Theme.text
                                            CustomTextCursor {}
                                            clip: true
                                            font {
                                                pixelSize: 12
                                                family: showInlinePw ? Theme.fontFamily : Theme.fontFamilyMonospace
                                            }

                                            Text {
                                                visible: inlinePwInput.text === ""
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: I18n.t("config.wifi.enter_password", "Ingresá la contraseña…")
                                                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)
                                                font {
                                                    pixelSize: 11
                                                    family: Theme.fontFamily
                                                }
                                            }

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

                                            MouseArea {
                                                anchors.fill: parent
                                                acceptedButtons: Qt.RightButton
                                                onClicked: (mouse) => {
                                                    if (mouse.button === Qt.RightButton) {
                                                        sharedContextMenu.open(parent);
                                                    }
                                                }
                                            }
                                        }

                                        // Botón Mostrar/Ocultar Contraseña
                                        Rectangle {
                                            implicitWidth: inlineTglText.implicitWidth + 10
                                            implicitHeight: 20
                                            radius: 4
                                            color: inlineTglHov.hovered
                                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                                                : "transparent"

                                            HoverHandler { id: inlineTglHov }

                                            Text {
                                                id: inlineTglText
                                                anchors.centerIn: parent
                                                text: inlinePwInput.showInlinePw ? I18n.t("config.wifi.hide", "Ocultar") : I18n.t("config.wifi.show", "Mostrar")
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
                                                onClicked: inlinePwInput.showInlinePw = !inlinePwInput.showInlinePw
                                            }
                                        }
                                    }
                                }

                                // Botones Cancelar y Conectar
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Item { Layout.fillWidth: true }

                                    NetworkActionButton {
                                        text: I18n.t("config.wifi.cancel", "Cancelar")
                                        btnColor: Theme.muted
                                        implicitHeight: 28
                                        fontSize: 10
                                        onClicked: {
                                            root.needsPassword = false;
                                            root.connectTarget = "";
                                        }
                                    }

                                    NetworkActionButton {
                                        text: I18n.t("config.wifi.connect", "Conectar")
                                        btnColor: Theme.success
                                        implicitHeight: 28
                                        fontSize: 10
                                        onClicked: {
                                            if (inlinePwInput.text.length > 0) {
                                                root.tryConnect(root.connectTarget, inlinePwInput.text);
                                                root.needsPassword = false;
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Separador horizontal
            NetworkSeparator { visible: root.wifiAvailable && savedModel.count > 0 }

            // ══════════════════════════════════════════════════════════════════
            // SECCIÓN 3: REDES GUARDADAS (SUELTO)
            // ══════════════════════════════════════════════════════════════════
            ColumnLayout {
                visible: root.wifiAvailable && savedModel.count > 0
                Layout.fillWidth: true
                spacing: 6

                // Cabecera
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Image {
                        width: 14
                        height: 14
                        source: Theme.iconsPath + "folder.svg"
                        sourceSize: Qt.size(14, 14)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: Theme.muted
                        }
                    }

                    Text {
                        text: (I18n.t("config.wifi.saved_networks", "Redes guardadas") + " (" + savedModel.count + ")").toUpperCase()
                        color: Theme.muted
                        font {
                            pixelSize: 10
                            bold: true
                            family: Theme.fontFamily
                            letterSpacing: 1.2
                        }
                    }
                }

                // Lista de Redes Guardadas (Sueltas)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Repeater {
                        model: savedModel

                        delegate: Rectangle {
                            id: savedItem
                            required property var model

                            Layout.fillWidth: true
                            implicitHeight: 38
                            radius: 8
                            color: svHov.hovered
                                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                                : "transparent"

                            HoverHandler { id: svHov }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 6
                                anchors.rightMargin: 6
                                spacing: 10

                                Image {
                                    width: 14
                                    height: 14
                                    Layout.alignment: Qt.AlignVCenter
                                    source: Theme.iconsPath + "wifi-3.svg"
                                    sourceSize: Qt.size(14, 14)
                                    opacity: 0.65
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        colorization: 1
                                        colorizationColor: Theme.muted
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: model.name
                                    color: Theme.text
                                    elide: Text.ElideRight
                                    font {
                                        pixelSize: 12
                                        family: Theme.fontFamily
                                    }
                                }

                                // Botón Conectar
                                NetworkActionButton {
                                    Layout.alignment: Qt.AlignVCenter
                                    text: I18n.t("config.wifi.connect", "Conectar")
                                    btnColor: Theme.success
                                    implicitHeight: 26
                                    fontSize: 10
                                    onClicked: root.connectSaved(model.name)
                                }

                                // Botón Olvidar
                                NetworkActionButton {
                                    Layout.alignment: Qt.AlignVCenter
                                    text: I18n.t("config.wifi.forget", "Olvidar")
                                    btnColor: Theme.warning
                                    implicitHeight: 26
                                    fontSize: 10
                                    onClicked: root.forgetSaved(model.name)
                                }
                            }
                        }
                    }
                }
            }

            // ══════════════════════════════════════════════════════════════════
            // SECCIÓN ETHERNET (SIEMPRE VISIBLE SI HAY NIC O PERFILES CABLEADOS)
            // ══════════════════════════════════════════════════════════════════
            NetworkSeparator {
                visible: root.wifiAvailable && (WifiState.ethernetAvailable || wiredProfilesModel.count > 0)
            }

            EthernetSection {
                id: ethernetSection
                visible: WifiState.ethernetAvailable || wiredProfilesModel.count > 0
                wiredModel: wiredProfilesModel
                contextMenu: sharedContextMenu
                onStatusMessage: (msg, ok) => root.showStatus(msg, ok)
                onOpenIpModal: (uuid, name, iface, isActive) => {
                    ipDnsModal.openForProfile(uuid, name, "802-3-ethernet", iface, isActive);
                }
                onRefreshRequested: profileRefreshTimer.restart()
            }

            // ══════════════════════════════════════════════════════════════════
            // SECCIÓN VPN (WIREGUARD / OPENVPN — AUTO-OCULTA SI NO HAY PERFILES)
            // ══════════════════════════════════════════════════════════════════
            NetworkSeparator {
                visible: vpnProfilesModel.count > 0
            }

            VpnSection {
                id: vpnSection
                visible: vpnProfilesModel.count > 0
                vpnModel: vpnProfilesModel
                onStatusMessage: (msg, ok) => root.showStatus(msg, ok)
                onRefreshRequested: profileRefreshTimer.restart()
            }

            // Estado vacío cuando no hay Wi-Fi, Ethernet ni VPN detectados
            Text {
                visible: !root.wifiAvailable
                    && !WifiState.ethernetAvailable
                    && wiredProfilesModel.count === 0
                    && vpnProfilesModel.count === 0
                Layout.fillWidth: true
                Layout.topMargin: 8
                text: I18n.t("config.wifi.eth_no_hardware", "No se detectó adaptador Wi-Fi ni interfaz Ethernet")
                color: Theme.muted
                font {
                    pixelSize: 12
                    family: Theme.fontFamily
                }
            }

            // Separador horizontal
            NetworkSeparator { visible: root.wifiAvailable && root.hotspotIface !== "" }

            // ══════════════════════════════════════════════════════════════════
            // SECCIÓN 4: ZONA WIFI (HOTSPOT) & P2P (SUELTO)
            // ══════════════════════════════════════════════════════════════════
            ColumnLayout {
                visible: root.wifiAvailable && root.hotspotIface !== ""
                Layout.fillWidth: true
                spacing: 8

                // Cabecera con Switch integrado
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Image {
                        width: 14
                        height: 14
                        source: Theme.iconsPath + "wifi-3.svg"
                        sourceSize: Qt.size(14, 14)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: Theme.muted
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            text: I18n.t("config.wifi.hotspot_title", "Zona WiFi (Hotspot)").toUpperCase()
                            color: Theme.muted
                            font {
                                pixelSize: 10
                                bold: true
                                family: Theme.fontFamily
                                letterSpacing: 1.2
                            }
                        }

                        Text {
                            text: root.hotspotActive
                                ? I18n.t("config.wifi.hotspot_active", "Activo · SSID: {ssid}").replace("{ssid}", root.hotspotSsid)
                                : I18n.t("config.wifi.hotspot_inactive", "Compartir conexión en {iface}").replace("{iface}", root.hotspotIface)
                            color: root.hotspotActive ? Theme.success : Theme.muted
                            font {
                                pixelSize: 11
                                family: Theme.fontFamily
                            }
                        }
                    }

                    NetworkSwitch {
                        checked: root.hotspotActive
                        enabled: !hotspotToggleProc.running
                        onToggled: root.toggleHotspot()
                    }
                }

                // Si Hotspot está ACTIVO: información de credenciales
                RowLayout {
                    visible: root.hotspotActive
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    spacing: 12

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: "SSID: " + root.hotspotSsid
                            color: Theme.text
                            font {
                                pixelSize: 11
                                bold: true
                                family: Theme.fontFamilyMonospace
                            }
                        }

                        Text {
                            text: I18n.t("config.wifi.password_label", "Contraseña:") + " " + root.hotspotPass
                            color: Theme.muted
                            font {
                                pixelSize: 11
                                family: Theme.fontFamilyMonospace
                            }
                        }
                    }

                    // Botón Copiar Contraseña
                    NetworkActionButton {
                        text: I18n.t("common.actions.copy", "Copiar")
                        btnColor: Theme.accent
                        implicitHeight: 26
                        fontSize: 10
                        onClicked: {
                            Quickshell.execDetached(["wl-copy", root.hotspotPass]);
                            root.showStatus(I18n.t("common.status.copied", "Copiado al portapapeles."), true);
                        }
                    }
                }

                // Si Hotspot está INACTIVO: campos editables limpios (sueltos)
                ColumnLayout {
                    visible: !root.hotspotActive
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    spacing: 8

                    // Fila SSID
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: "SSID"
                            color: Theme.muted
                            Layout.preferredWidth: 80
                            font {
                                pixelSize: 11
                                family: Theme.fontFamily
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 30
                            radius: 6
                            color: "transparent"
                            border.color: hsSsidIn.activeFocus
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.75)
                                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                            border.width: 1

                            TextInput {
                                id: hsSsidIn
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                verticalAlignment: TextInput.AlignVCenter
                                color: Theme.text
                                CustomTextCursor {}
                                clip: true
                                Component.onCompleted: text = ConfigAppState.hotspotEditSsid
                                onTextChanged: ConfigAppState.hotspotEditSsid = text
                                font {
                                    pixelSize: 12
                                    family: Theme.fontFamily
                                }

                                Text {
                                    visible: hsSsidIn.text === ""
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Quickshell-Hotspot"
                                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)
                                    font {
                                        pixelSize: 11
                                        family: Theme.fontFamily
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.RightButton
                                    onClicked: (mouse) => {
                                        if (mouse.button === Qt.RightButton) {
                                            sharedContextMenu.open(parent);
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Fila Contraseña
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: I18n.t("config.wifi.password_label", "Contraseña:")
                            color: Theme.muted
                            Layout.preferredWidth: 80
                            font {
                                pixelSize: 11
                                family: Theme.fontFamily
                            }
                        }

                        Rectangle {
                            id: hsPassWrapper
                            property bool showPassword: false
                            Layout.fillWidth: true
                            implicitHeight: 30
                            radius: 6
                            color: "transparent"
                            border.color: hsPassIn.activeFocus
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.75)
                                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                            border.width: 1

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 6
                                spacing: 6

                                TextInput {
                                    id: hsPassIn
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: Theme.text
                                    echoMode: hsPassWrapper.showPassword ? TextInput.Normal : TextInput.Password
                                    CustomTextCursor {}
                                    clip: true
                                    Component.onCompleted: text = ConfigAppState.hotspotEditPass
                                    onTextChanged: ConfigAppState.hotspotEditPass = text
                                    font {
                                        family: hsPassWrapper.showPassword ? Theme.fontFamily : Theme.fontFamilyMonospace
                                        pixelSize: 12
                                    }

                                    Text {
                                        visible: hsPassIn.text === ""
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: I18n.t("config.wifi.autogenerated_pass", "Auto-generada si está vacía")
                                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)
                                        font {
                                            pixelSize: 11
                                            family: Theme.fontFamily
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.RightButton
                                        onClicked: (mouse) => {
                                            if (mouse.button === Qt.RightButton) {
                                                sharedContextMenu.open(parent);
                                            }
                                        }
                                    }
                                }

                                // Botón Mostrar/Ocultar
                                Rectangle {
                                    implicitWidth: hsTglLbl.implicitWidth + 10
                                    implicitHeight: 20
                                    radius: 4
                                    color: hsTglHov.hovered
                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                                        : "transparent"

                                    HoverHandler { id: hsTglHov }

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
                                }
                            }
                        }
                    }
                }

                // Sección WiFi Direct (P2P) integrada y limpia
                ColumnLayout {
                    visible: root.p2pSupported
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                text: I18n.t("config.wifi.p2p_title", "WiFi Direct (P2P)").toUpperCase()
                                color: Theme.muted
                                font {
                                    pixelSize: 10
                                    bold: true
                                    family: Theme.fontFamily
                                    letterSpacing: 1.2
                                }
                            }

                            Text {
                                text: I18n.t("config.wifi.p2p_warning", "Experimental — requiere soporte P2P en el controlador.")
                                color: Theme.muted
                                font {
                                    pixelSize: 10
                                    family: Theme.fontFamily
                                }
                            }
                        }

                        Rectangle {
                            implicitWidth: p2pLbl.implicitWidth + 14
                            implicitHeight: 24
                            radius: 6
                            color: p2pHov.hovered
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                                : "transparent"
                            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.30)
                            border.width: 1

                            HoverHandler { id: p2pHov }

                            Text {
                                id: p2pLbl
                                anchors.centerIn: parent
                                text: root.p2pScanning
                                    ? I18n.t("config.wifi.p2p_searching", "Buscando…")
                                    : I18n.t("config.wifi.p2p_search", "Buscar P2P")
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
                                onClicked: root.p2pStartScan()
                            }
                        }
                    }

                    Repeater {
                        model: p2pPeersModel
                        delegate: Text {
                            required property var model
                            Layout.fillWidth: true
                            text: "• " + model.name + " (" + model.mac + ")"
                            color: Theme.text
                            font {
                                pixelSize: 11
                                family: Theme.fontFamilyMonospace
                            }
                        }
                    }
                }
            }

            Item { implicitHeight: 12 }
        }

        layer.effect: MultiEffect {
            blurEnabled: HyprlandConfig.blurEnabled && Theme.animationsEnabled && !GamemodeService.gamemodeActive
            blur: 0.65
            blurMax: HyprlandConfig.quickshellBlurMax
        }
    }

    // ──────────────────────────────────────────────────────────────────────────
    // MODAL QR OVERLAY
    // ──────────────────────────────────────────────────────────────────────────
    Rectangle {
        anchors.fill: parent
        visible: root.qrVisible
        radius: 20
        z: 100
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.92)

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 12

            Item { Layout.fillHeight: true }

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

            // QR Container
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

                Text {
                    text: root.qrShowPassword ? root.qrPassword : "••••••••"
                    color: Theme.text
                    font {
                        pixelSize: 11
                        bold: true
                        family: Theme.fontFamilyMonospace
                    }
                }

                Rectangle {
                    implicitWidth: showPwLbl.implicitWidth + 10
                    implicitHeight: 20
                    radius: 4
                    color: showPwHov.hovered
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                        : "transparent"

                    HoverHandler { id: showPwHov }

                    Text {
                        id: showPwLbl
                        anchors.centerIn: parent
                        text: root.qrShowPassword ? I18n.t("config.wifi.hide", "Ocultar") : I18n.t("config.wifi.show", "Mostrar")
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
                        onClicked: root.qrShowPassword = !root.qrShowPassword
                    }
                }
            }

            NetworkActionButton {
                Layout.alignment: Qt.AlignHCenter
                text: I18n.t("config.wifi.close", "Cerrar")
                btnColor: Theme.muted
                textColor: Theme.text
                implicitHeight: 32
                onClicked: root.qrVisible = false
            }

            Item { Layout.fillHeight: true }
        }
    }

    // ──────────────────────────────────────────────────────────────────────────
    // MODAL IP / DNS OVERLAY (ETHERNET Y WIFI)
    // ──────────────────────────────────────────────────────────────────────────
    IpDnsModal {
        id: ipDnsModal
        contextMenu: sharedContextMenu
        onApplied: (uuid, ok, message) => {
            root.showStatus(message, ok);
            profileRefreshTimer.restart();
            ethernetSection.refreshDetails();
        }
    }

    ContextMenu { id: sharedContextMenu }
}
