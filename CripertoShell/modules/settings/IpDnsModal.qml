import "."
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

Item {
    id: modalRoot

    readonly property bool isOpen: modalShell.isOpen
    readonly property bool modalActive: modalShell.modalActive
    readonly property bool isShowing: modalShell.isShowing
    property bool loading: false
    property bool saving: false
    property string targetUuid: ""
    property string targetName: ""
    property string targetType: ""
    property string targetIface: ""
    property bool targetActive: false
    property string errorText: ""
    property var contextMenu: null

    property string ip4Method: "auto"
    property string ip4Address: ""
    property string ip4Gateway: ""
    property string ip4Dns: ""
    property bool ip4IgnoreAutoDns: false

    property string ip6Method: "auto"
    property string ip6OrigMethod: "auto"
    property string ip6Address: ""
    property string ip6Gateway: ""
    property string ip6Dns: ""

    property string _loadBuffer: ""
    property string _lastErrOut: ""

    signal applied(string uuid, bool ok, string message)

    anchors.fill: parent
    z: 100

    function openForProfile(uuid, name, conType, iface, active, originItem) {
        if (!uuid || uuid === "") return;
        modalRoot.targetUuid = String(uuid);
        modalRoot.targetName = String(name || "");
        modalRoot.targetType = String(conType || "");
        modalRoot.targetIface = String(iface || "");
        modalRoot.targetActive = !!active;
        modalRoot.errorText = "";
        modalRoot.loading = true;
        modalRoot.saving = false;

        modalRoot.ip4Method = "auto";
        modalRoot.ip4Address = "";
        modalRoot.ip4Gateway = "";
        modalRoot.ip4Dns = "";
        modalRoot.ip4IgnoreAutoDns = false;
        modalRoot.ip6Method = "auto";
        modalRoot.ip6OrigMethod = "auto";
        modalRoot.ip6Address = "";
        modalRoot.ip6Gateway = "";
        modalRoot.ip6Dns = "";

        loadProc.running = false;
        loadProc.command = [
            "env", "LC_ALL=C.UTF-8", "nmcli", "-t", "-e", "no",
            "-f", "connection.id,connection.interface-name,ipv4.method,ipv4.addresses,ipv4.gateway,ipv4.dns,ipv4.ignore-auto-dns,ipv6.method,ipv6.addresses,ipv6.gateway,ipv6.dns",
            "connection", "show", "uuid", modalRoot.targetUuid
        ];
        loadProc.running = true;
        modalShell.openFrom(originItem || null);
    }

    function _cleanupOnClose() {
        loadProc.running = false;
        modifyProc.running = false;
        reapplyProc.running = false;
        activateProc.running = false;
        modalRoot.loading = false;
        modalRoot.saving = false;
    }

    function close() {
        _cleanupOnClose();
        modalShell.close();
    }

    function _isValidIpv4(ip) {
        var s = (ip || "").trim();
        var parts = s.split(".");
        if (parts.length !== 4) return false;
        for (var i = 0; i < 4; i++) {
            if (!/^\d{1,3}$/.test(parts[i])) return false;
            var n = parseInt(parts[i], 10);
            if (isNaN(n) || n < 0 || n > 255) return false;
        }
        return true;
    }

    function _maskToCidr(mask) {
        if (!_isValidIpv4(mask)) return -1;
        var p = mask.trim().split(".");
        var val = ((parseInt(p[0], 10) << 24) >>> 0)
                | ((parseInt(p[1], 10) << 16) >>> 0)
                | ((parseInt(p[2], 10) << 8) >>> 0)
                | (parseInt(p[3], 10) >>> 0);
        if (val === 0) return -1;
        var bits = 0;
        var zeroSeen = false;
        for (var b = 31; b >= 0; b--) {
            var bitSet = ((val >>> b) & 1) === 1;
            if (bitSet) {
                if (zeroSeen) return -1;
                bits++;
            } else {
                zeroSeen = true;
            }
        }
        return (bits >= 1 && bits <= 32) ? bits : -1;
    }

    function _parseIpv4CidrList(raw) {
        var tokens = (raw || "").split(",");
        var out = [];
        for (var i = 0; i < tokens.length; i++) {
            var t = tokens[i].trim();
            if (t === "") continue;
            var slash = t.indexOf("/");
            if (slash === -1) return null;
            var ip = t.slice(0, slash).trim();
            var suffix = t.slice(slash + 1).trim();
            if (!_isValidIpv4(ip)) return null;
            var prefix = -1;
            if (/^\d{1,2}$/.test(suffix)) {
                var n = parseInt(suffix, 10);
                if (n >= 1 && n <= 32) prefix = n;
            } else {
                prefix = _maskToCidr(suffix);
            }
            if (prefix === -1) return null;
            out.push(ip + "/" + prefix);
        }
        return out.length > 0 ? out.join(",") : null;
    }

    function _isValidIpv6(ip) {
        var s = (ip || "").trim();
        var zoneIdx = s.indexOf("%");
        if (zoneIdx !== -1) s = s.slice(0, zoneIdx);
        if (s === "" || s.indexOf(":") === -1 || /\s/.test(s)) return false;
        var dbl = s.split("::");
        if (dbl.length > 2) return false;
        var left = dbl[0] === "" ? [] : dbl[0].split(":");
        var right = (dbl.length === 2 && dbl[1] !== "") ? dbl[1].split(":") : [];
        if (dbl.length === 1 && left.length !== 8) return false;
        if (dbl.length === 2 && (left.length + right.length) >= 8) return false;
        var all = left.concat(right);
        for (var i = 0; i < all.length; i++) {
            if (!/^[0-9a-fA-F]{1,4}$/.test(all[i])) return false;
        }
        return true;
    }

    function _parseIpv6CidrList(raw) {
        var tokens = (raw || "").split(",");
        var out = [];
        for (var i = 0; i < tokens.length; i++) {
            var t = tokens[i].trim();
            if (t === "") continue;
            var slash = t.indexOf("/");
            if (slash === -1) return null;
            var ip = t.slice(0, slash).trim();
            var suffix = t.slice(slash + 1).trim();
            if (!_isValidIpv6(ip) || !/^\d{1,3}$/.test(suffix)) return null;
            var p = parseInt(suffix, 10);
            if (isNaN(p) || p < 1 || p > 128) return null;
            out.push(ip + "/" + p);
        }
        return out.length > 0 ? out.join(",") : null;
    }

    function _isValidHostname(h) {
        if (!h || h === "" || /\s/.test(h) || h.indexOf("#") !== -1) return false;
        var clean = (h.length > 1 && h.charAt(h.length - 1) === ".") ? h.slice(0, -1) : h;
        if (clean === "" || clean.length > 253) return false;
        var labels = clean.split(".");
        for (var i = 0; i < labels.length; i++) {
            if (!/^[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$/.test(labels[i])) return false;
        }
        return true;
    }

    function _isValidDnsToken(token, isV6) {
        var body = (token || "").trim();
        if (body === "") return false;
        var low = body.toLowerCase();
        if (low.indexOf("dns+tls://") === 0) body = body.slice(10);
        else if (low.indexOf("dns+udp://") === 0) body = body.slice(10);

        var hashIdx = body.indexOf("#");
        if (hashIdx !== -1) {
            var host = body.slice(hashIdx + 1);
            if (!_isValidHostname(host)) return false;
            body = body.slice(0, hashIdx);
        }
        if (body === "") return false;

        if (isV6) {
            if (body.charAt(0) === "[") {
                var closeIdx = body.indexOf("]");
                if (closeIdx <= 1) return false;
                var inner = body.slice(1, closeIdx);
                var suffix = body.slice(closeIdx + 1);
                if (suffix !== "") {
                    if (!/^:\d{1,5}$/.test(suffix)) return false;
                    var p6 = parseInt(suffix.slice(1), 10);
                    if (isNaN(p6) || p6 < 1 || p6 > 65535) return false;
                }
                return _isValidIpv6(inner);
            }
            return _isValidIpv6(body);
        }

        var colonIdx = body.indexOf(":");
        if (colonIdx !== -1) {
            var portStr = body.slice(colonIdx + 1);
            if (!/^\d{1,5}$/.test(portStr)) return false;
            var p4 = parseInt(portStr, 10);
            if (isNaN(p4) || p4 < 1 || p4 > 65535) return false;
            body = body.slice(0, colonIdx);
        }
        return _isValidIpv4(body);
    }

    function _normalizeDnsList(raw, isV6) {
        var parts = (raw || "").trim().split(/[\s,;]+/);
        var out = [];
        for (var i = 0; i < parts.length; i++) {
            var token = parts[i].trim();
            if (token === "") continue;
            if (!_isValidDnsToken(token, isV6)) return null;
            out.push(token);
        }
        return out.join(",");
    }

    function _applySettings() {
        if (modalRoot.loading || modalRoot.saving) return;
        modalRoot.errorText = "";

        var args = [
            "env", "LC_ALL=C.UTF-8", "nmcli", "connection", "modify",
            "uuid", modalRoot.targetUuid
        ];

        // Validar y armar IPv4
        var v4Dns = _normalizeDnsList(modalRoot.ip4Dns, false);
        if (v4Dns === null) {
            modalRoot.errorText = I18n.t("config.wifi.ip_err_ipv4_dns", "Uno o más servidores DNS IPv4 no son válidos.");
            return;
        }

        if (modalRoot.ip4Method === "manual") {
            var v4Cidr = _parseIpv4CidrList(modalRoot.ip4Address);
            if (v4Cidr === null) {
                modalRoot.errorText = I18n.t("config.wifi.ip_err_ipv4_cidr", "Ingresá una IPv4 con prefijo CIDR válido (ej. 192.168.1.50/24).");
                return;
            }
            var v4Gw = modalRoot.ip4Gateway.trim();
            if (v4Gw !== "" && !_isValidIpv4(v4Gw)) {
                modalRoot.errorText = I18n.t("config.wifi.ip_err_ipv4_gw", "La puerta de enlace IPv4 no es válida.");
                return;
            }
            args.push(
                "ipv4.method", "manual",
                "ipv4.addresses", v4Cidr,
                "ipv4.gateway", v4Gw,
                "ipv4.dns", v4Dns,
                "ipv4.ignore-auto-dns", v4Dns !== "" ? "yes" : "no"
            );
        } else {
            args.push(
                "ipv4.method", "auto",
                "ipv4.addresses", "",
                "ipv4.gateway", "",
                "ipv4.dns", v4Dns,
                "ipv4.ignore-auto-dns", (v4Dns !== "" && modalRoot.ip4IgnoreAutoDns) ? "yes" : "no"
            );
        }

        // Validar y armar IPv6
        var nmV6Method = modalRoot.ip6Method;
        if (nmV6Method === "auto" && modalRoot.ip6OrigMethod === "dhcp") {
            nmV6Method = "dhcp";
        } else if (nmV6Method === "disabled" && modalRoot.ip6OrigMethod === "ignore") {
            nmV6Method = "disabled";
        }

        if (modalRoot.ip6Method === "manual") {
            var v6Cidr = _parseIpv6CidrList(modalRoot.ip6Address);
            if (v6Cidr === null) {
                modalRoot.errorText = I18n.t("config.wifi.ip_err_ipv6_cidr", "Ingresá una IPv6 con prefijo válido (ej. fd00::10/64).");
                return;
            }
            var v6Gw = modalRoot.ip6Gateway.trim();
            if (v6Gw !== "" && !_isValidIpv6(v6Gw)) {
                modalRoot.errorText = I18n.t("config.wifi.ip_err_ipv6_gw", "La puerta de enlace IPv6 no es válida.");
                return;
            }
            var v6Dns = _normalizeDnsList(modalRoot.ip6Dns, true);
            if (v6Dns === null) {
                modalRoot.errorText = I18n.t("config.wifi.ip_err_ipv6_dns", "Uno o más servidores DNS IPv6 no son válidos.");
                return;
            }
            args.push(
                "ipv6.method", "manual",
                "ipv6.addresses", v6Cidr,
                "ipv6.gateway", v6Gw,
                "ipv6.dns", v6Dns,
                "ipv6.ignore-auto-dns", v6Dns !== "" ? "yes" : "no"
            );
        } else {
            args.push(
                "ipv6.method", nmV6Method,
                "ipv6.addresses", "",
                "ipv6.gateway", "",
                "ipv6.dns", "",
                "ipv6.ignore-auto-dns", "no"
            );
        }

        modalRoot.saving = true;
        modalRoot._lastErrOut = "";
        modifyProc.command = args;
        modifyProc.running = true;
    }

    function _parseLoadedProfile(rawText) {
        var lines = (rawText || "").split("\n");
        var v4Method = "auto";
        var v6Method = "auto";
        for (var i = 0; i < lines.length; i++) {
            var line = lines[i].trim();
            if (line === "") continue;
            var sep = line.indexOf(":");
            if (sep === -1) continue;
            var key = line.slice(0, sep).trim();
            var val = line.slice(sep + 1).trim();

            if (key === "connection.id" && val !== "") {
                modalRoot.targetName = val;
            } else if (key === "connection.interface-name" && val !== "" && modalRoot.targetIface === "") {
                modalRoot.targetIface = val;
            } else if (key === "ipv4.method") {
                v4Method = (val === "manual") ? "manual" : "auto";
            } else if (key === "ipv4.addresses") {
                modalRoot.ip4Address = val;
            } else if (key === "ipv4.gateway") {
                modalRoot.ip4Gateway = val;
            } else if (key === "ipv4.dns") {
                modalRoot.ip4Dns = val;
            } else if (key === "ipv4.ignore-auto-dns") {
                modalRoot.ip4IgnoreAutoDns = (val === "yes" || val === "true");
            } else if (key === "ipv6.method") {
                modalRoot.ip6OrigMethod = val;
                if (val === "manual") v6Method = "manual";
                else if (val === "disabled" || val === "ignore") v6Method = "disabled";
                else v6Method = "auto";
            } else if (key === "ipv6.addresses") {
                modalRoot.ip6Address = val;
            } else if (key === "ipv6.gateway") {
                modalRoot.ip6Gateway = val;
            } else if (key === "ipv6.dns") {
                modalRoot.ip6Dns = val;
            }
        }
        modalRoot.ip4Method = v4Method;
        modalRoot.ip6Method = v6Method;
    }

    Process {
        id: loadProc
        running: false
        onRunningChanged: {
            if (running) {
                modalRoot._loadBuffer = "";
            }
        }
        stdout: StdioCollector {
            onStreamFinished: {
                modalRoot._loadBuffer = text;
            }
        }
        onExited: (code, status) => {
            modalRoot.loading = false;
            if (code === 0) {
                modalRoot._parseLoadedProfile(modalRoot._loadBuffer);
            } else {
                modalRoot.errorText = I18n.t("config.wifi.ip_load_error", "No se pudo leer el perfil seleccionado.");
            }
        }
    }

    Process {
        id: modifyProc
        running: false
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim() !== "") modalRoot._lastErrOut = text.trim();
            }
        }
        onExited: (code, status) => {
            if (code !== 0) {
                modalRoot.saving = false;
                modalRoot.errorText = modalRoot._lastErrOut !== ""
                    ? modalRoot._lastErrOut
                    : I18n.t("config.wifi.ip_apply_error", "No se pudo aplicar la configuración IP/DNS.");
                return;
            }
            if (modalRoot.targetActive && modalRoot.targetIface !== "") {
                reapplyProc.command = ["env", "LC_ALL=C.UTF-8", "nmcli", "device", "reapply", modalRoot.targetIface];
                reapplyProc.running = true;
            } else {
                var okMsg = I18n.t("config.wifi.ip_applied", "Configuración IP/DNS aplicada a \"{name}\".").replace("{name}", modalRoot.targetName);
                var okUuid = modalRoot.targetUuid;
                modalRoot.close();
                modalRoot.applied(okUuid, true, okMsg);
            }
        }
    }

    Process {
        id: reapplyProc
        running: false
        onExited: (code, status) => {
            if (code === 0) {
                var okMsg = I18n.t("config.wifi.ip_applied", "Configuración IP/DNS aplicada a \"{name}\".").replace("{name}", modalRoot.targetName);
                var okUuid = modalRoot.targetUuid;
                modalRoot.close();
                modalRoot.applied(okUuid, true, okMsg);
            } else {
                activateProc.command = ["env", "LC_ALL=C.UTF-8", "nmcli", "connection", "up", "uuid", modalRoot.targetUuid];
                activateProc.running = true;
            }
        }
    }

    Process {
        id: activateProc
        running: false
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim() !== "") modalRoot._lastErrOut = text.trim();
            }
        }
        onExited: (code, status) => {
            if (code === 0) {
                var okMsg = I18n.t("config.wifi.ip_applied", "Configuración IP/DNS aplicada a \"{name}\".").replace("{name}", modalRoot.targetName);
                var okUuid = modalRoot.targetUuid;
                modalRoot.close();
                modalRoot.applied(okUuid, true, okMsg);
            } else {
                modalRoot.saving = false;
                modalRoot.errorText = modalRoot._lastErrOut !== ""
                    ? modalRoot._lastErrOut
                    : I18n.t("config.wifi.ip_apply_error", "No se pudo aplicar la configuración IP/DNS.");
            }
        }
    }

    Component.onDestruction: modalRoot._cleanupOnClose()

    MorphModalShell {
        id: modalShell
        contextMenu: modalRoot.contextMenu
        maxModalWidth: 540
        maxModalHeight: 490
        originIconName: "settings.svg"
        onClosed: modalRoot._cleanupOnClose()

        Flickable {
            id: modalFlick
            anchors.fill: parent
            anchors.margins: 20
            contentHeight: modalCol.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ScrollBar.vertical: CustomScrollBar { id: modalVbar }

            ColumnLayout {
                id: modalCol
                width: modalFlick.width - modalVbar.reservedSpace
                height: Math.max(implicitHeight, modalFlick.height)
                spacing: 12

                // Cabecera modal
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Image {
                        width: 18
                        height: 18
                        sourceSize: Qt.size(18, 18)
                        source: Theme.iconsPath + (modalRoot.targetType === "802-11-wireless" ? "wifi-3.svg" : "ethernet.svg")
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: Theme.accent
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            Layout.fillWidth: true
                            text: I18n.t("config.wifi.ip_modal_title", "Configuración IP y DNS")
                            color: Theme.text
                            elide: Text.ElideRight
                            font {
                                pixelSize: 16
                                bold: true
                                family: Theme.fontFamilyDisplay
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: modalRoot.targetName + (modalRoot.targetIface !== "" ? " • " + modalRoot.targetIface : "")
                            color: Theme.muted
                            elide: Text.ElideRight
                            font {
                                pixelSize: 11
                                family: Theme.fontFamily
                            }
                        }
                    }
                }

                // Error de validación / nmcli
                Rectangle {
                    id: errBanner
                    visible: modalRoot.errorText !== ""
                    Layout.fillWidth: true
                    implicitHeight: errRow.implicitHeight + 16
                    radius: 8
                    color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.12)
                    border.color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.30)
                    border.width: 1

                    RowLayout {
                        id: errRow
                        anchors {
                            top: parent.top
                            left: parent.left
                            right: parent.right
                            margins: 8
                        }
                        spacing: 8

                        Image {
                            Layout.alignment: Qt.AlignVCenter
                            width: 14
                            height: 14
                            sourceSize: Qt.size(14, 14)
                            source: Theme.iconsPath + "alert.svg"
                            layer.enabled: errBanner.visible
                            layer.effect: MultiEffect {
                                colorization: 1
                                colorizationColor: Theme.warning
                            }
                        }

                        Text {
                            id: errTxt
                            Layout.fillWidth: true
                            text: modalRoot.errorText
                            color: Theme.warning
                            wrapMode: Text.Wrap
                            font {
                                pixelSize: 11
                                bold: true
                                family: Theme.fontFamily
                            }
                        }
                    }
                }

                // Cargando perfil
                Text {
                    visible: modalRoot.loading
                    Layout.fillWidth: true
                    text: I18n.t("common.status.loading", "Cargando…")
                    color: Theme.muted
                    font {
                        pixelSize: 11
                        family: Theme.fontFamily
                    }
                }

                // SECCIÓN IPv4
                ColumnLayout {
                    visible: !modalRoot.loading
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: I18n.t("config.wifi.ip_ipv4_section", "IPv4").toUpperCase()
                        color: Theme.muted
                        font {
                            pixelSize: 10
                            bold: true
                            family: Theme.fontFamily
                            letterSpacing: 1.2
                        }
                    }

                    // Selector DHCP / Manual
                    SettingsSegmentedPicker {
                        active: !modalRoot.saving
                        labelPixelSize: Theme.fontSizeBodySecondary
                        readonly property real _h2: Theme.color2.hsvHue >= 0 ? Theme.color2.hsvHue : 0.0
                        unselectedColor: Qt.hsva(_h2, Math.min(1, Theme.color2.hsvSaturation * 0.70), Math.min(1, Math.max(0.78, Theme.color2.hsvValue + 0.12)), 0.86)
                        unselectedHoverColor: Qt.hsva(_h2, Theme.color2.hsvSaturation, Math.min(1, Theme.color2.hsvValue + 0.15), 1.0)
                        containerColor: Qt.hsva(_h2, Math.min(1, Theme.color2.hsvSaturation * 0.55), Math.max(0.05, Theme.color2.hsvValue * 0.35), 0.16)
                        containerBorderColor: Qt.hsva(_h2, Math.min(1, Theme.color2.hsvSaturation * 0.70), Theme.color2.hsvValue, 0.24)
                        indicatorColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                        indicatorBorderColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42)
                        options: [
                            { value: "auto", label: I18n.t("config.wifi.ip_method_dhcp", "Automático (DHCP)") },
                            { value: "manual", label: I18n.t("config.wifi.ip_method_manual", "Manual (Estática)") }
                        ]
                        currentValue: modalRoot.ip4Method
                        onSelected: (val) => { modalRoot.ip4Method = val; }
                    }

                    // IPv4/CIDR y Gateway (solo en Manual)
                    ColumnLayout {
                        visible: modalRoot.ip4Method === "manual"
                        Layout.fillWidth: true
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Text {
                                text: I18n.t("config.wifi.ip_address_cidr", "IPv4 / Máscara")
                                color: Theme.muted
                                Layout.preferredWidth: 115
                                elide: Text.ElideRight
                                font {
                                    pixelSize: 11
                                    family: Theme.fontFamily
                                }
                            }

                            NetworkFieldInput {
                                id: v4AddrInput
                                text: modalRoot.ip4Address
                                onTextChanged: if (modalRoot.ip4Address !== text) modalRoot.ip4Address = text
                                placeholderText: I18n.t("config.wifi.ip_cidr_placeholder", "Ej: 192.168.1.50/24 o /255.255.255.0")
                                fontFamily: Theme.fontFamilyMonospace
                                enabled: !modalRoot.saving
                                contextMenu: modalRoot.contextMenu
                                onAccepted: modalRoot._applySettings()
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Text {
                                text: I18n.t("config.wifi.ip_gateway", "Puerta de enlace")
                                color: Theme.muted
                                Layout.preferredWidth: 115
                                elide: Text.ElideRight
                                font {
                                    pixelSize: 11
                                    family: Theme.fontFamily
                                }
                            }

                            NetworkFieldInput {
                                text: modalRoot.ip4Gateway
                                onTextChanged: if (modalRoot.ip4Gateway !== text) modalRoot.ip4Gateway = text
                                placeholderText: I18n.t("config.wifi.ip_gateway_placeholder", "Ej: 192.168.1.1 (opcional)")
                                fontFamily: Theme.fontFamilyMonospace
                                enabled: !modalRoot.saving
                                contextMenu: modalRoot.contextMenu
                                onAccepted: modalRoot._applySettings()
                            }
                        }
                    }

                    // DNS IPv4 (disponible en Manual y opcionalmente en DHCP)
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: I18n.t("config.wifi.ip_dns", "Servidores DNS")
                            color: Theme.muted
                            Layout.preferredWidth: 115
                            elide: Text.ElideRight
                            font {
                                pixelSize: 11
                                family: Theme.fontFamily
                            }
                        }

                        NetworkFieldInput {
                            text: modalRoot.ip4Dns
                            onTextChanged: if (modalRoot.ip4Dns !== text) modalRoot.ip4Dns = text
                            placeholderText: I18n.t("config.wifi.ip_dns_placeholder", "Ej: 1.1.1.1, 8.8.8.8")
                            fontFamily: Theme.fontFamilyMonospace
                            enabled: !modalRoot.saving
                            contextMenu: modalRoot.contextMenu
                            onAccepted: modalRoot._applySettings()
                        }
                    }

                    // Switch ignore-auto-dns en modo DHCP cuando se ingresan DNS personalizados
                    RowLayout {
                        visible: modalRoot.ip4Method === "auto" && modalRoot.ip4Dns.trim() !== ""
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            Layout.fillWidth: true
                            text: I18n.t("config.wifi.ip_ignore_auto_dns", "Usar solo estos DNS (ignorar DNS del router)")
                            color: Theme.text
                            elide: Text.ElideRight
                            font {
                                pixelSize: 11
                                family: Theme.fontFamily
                            }
                        }

                        SettingsSwitch {
                            checked: modalRoot.ip4IgnoreAutoDns
                            enabled: !modalRoot.saving
                            onToggled: modalRoot.ip4IgnoreAutoDns = !modalRoot.ip4IgnoreAutoDns
                        }
                    }
                }

                SettingsHeader { lineOnly: true; topSpacing: 4; bottomSpacing: 4; visible: !modalRoot.loading }

                // SECCIÓN IPv6
                ColumnLayout {
                    visible: !modalRoot.loading
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: I18n.t("config.wifi.ip_ipv6_section", "IPv6").toUpperCase()
                        color: Theme.muted
                        font {
                            pixelSize: 10
                            bold: true
                            family: Theme.fontFamily
                            letterSpacing: 1.2
                        }
                    }

                    SettingsSegmentedPicker {
                        active: !modalRoot.saving
                        labelPixelSize: Theme.fontSizeBodySecondary
                        readonly property real _h2: Theme.color2.hsvHue >= 0 ? Theme.color2.hsvHue : 0.0
                        unselectedColor: Qt.hsva(_h2, Math.min(1, Theme.color2.hsvSaturation * 0.70), Math.min(1, Math.max(0.78, Theme.color2.hsvValue + 0.12)), 0.86)
                        unselectedHoverColor: Qt.hsva(_h2, Theme.color2.hsvSaturation, Math.min(1, Theme.color2.hsvValue + 0.15), 1.0)
                        containerColor: Qt.hsva(_h2, Math.min(1, Theme.color2.hsvSaturation * 0.55), Math.max(0.05, Theme.color2.hsvValue * 0.35), 0.16)
                        containerBorderColor: Qt.hsva(_h2, Math.min(1, Theme.color2.hsvSaturation * 0.70), Theme.color2.hsvValue, 0.24)
                        indicatorColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                        indicatorBorderColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42)
                        options: [
                            { value: "auto", label: I18n.t("config.wifi.ip_method_auto", "Automático") },
                            { value: "manual", label: I18n.t("config.wifi.ip_method_manual", "Manual (Estática)") },
                            { value: "disabled", label: I18n.t("config.wifi.ip_method_disabled", "Deshabilitado") }
                        ]
                        currentValue: modalRoot.ip6Method
                        onSelected: (val) => { modalRoot.ip6Method = val; }
                    }

                    ColumnLayout {
                        visible: modalRoot.ip6Method === "manual"
                        Layout.fillWidth: true
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Text {
                                text: I18n.t("config.wifi.ip_ipv6_address", "IPv6 / Prefijo")
                                color: Theme.muted
                                Layout.preferredWidth: 115
                                elide: Text.ElideRight
                                font {
                                    pixelSize: 11
                                    family: Theme.fontFamily
                                }
                            }

                            NetworkFieldInput {
                                text: modalRoot.ip6Address
                                onTextChanged: if (modalRoot.ip6Address !== text) modalRoot.ip6Address = text
                                placeholderText: I18n.t("config.wifi.ip_ipv6_placeholder", "Ej: 2001:db8::10/64")
                                fontFamily: Theme.fontFamilyMonospace
                                enabled: !modalRoot.saving
                                contextMenu: modalRoot.contextMenu
                                onAccepted: modalRoot._applySettings()
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Text {
                                text: I18n.t("config.wifi.ip_gateway", "Puerta de enlace")
                                color: Theme.muted
                                Layout.preferredWidth: 115
                                elide: Text.ElideRight
                                font {
                                    pixelSize: 11
                                    family: Theme.fontFamily
                                }
                            }

                            NetworkFieldInput {
                                text: modalRoot.ip6Gateway
                                onTextChanged: if (modalRoot.ip6Gateway !== text) modalRoot.ip6Gateway = text
                                placeholderText: I18n.t("config.wifi.ip_ipv6_gateway_placeholder", "Ej: fe80::1 (opcional)")
                                fontFamily: Theme.fontFamilyMonospace
                                enabled: !modalRoot.saving
                                contextMenu: modalRoot.contextMenu
                                onAccepted: modalRoot._applySettings()
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Text {
                                text: I18n.t("config.wifi.ip_dns", "Servidores DNS")
                                color: Theme.muted
                                Layout.preferredWidth: 115
                                elide: Text.ElideRight
                                font {
                                    pixelSize: 11
                                    family: Theme.fontFamily
                                }
                            }

                            NetworkFieldInput {
                                text: modalRoot.ip6Dns
                                onTextChanged: if (modalRoot.ip6Dns !== text) modalRoot.ip6Dns = text
                                placeholderText: I18n.t("config.wifi.ip_ipv6_dns_placeholder", "Ej: 2606:4700:4700::1111")
                                fontFamily: Theme.fontFamilyMonospace
                                enabled: !modalRoot.saving
                                contextMenu: modalRoot.contextMenu
                                onAccepted: modalRoot._applySettings()
                            }
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                // Pie de acciones
                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    spacing: 8

                    Item { Layout.fillWidth: true }

                    NetworkActionButton {
                        text: I18n.t("config.wifi.cancel", "Cancelar")
                        btnColor: Theme.color2
                        subtle: true
                        implicitHeight: 30
                        active: !modalRoot.saving
                        onClicked: modalRoot.close()
                    }

                    NetworkActionButton {
                        text: modalRoot.saving
                            ? I18n.t("config.wifi.ip_saving", "Aplicando…")
                            : I18n.t("config.wifi.ip_save", "Aplicar")
                        btnColor: Theme.success
                        implicitHeight: 30
                        active: !modalRoot.loading && !modalRoot.saving
                        onClicked: modalRoot._applySettings()
                    }
                }
            }
        }
    }
}
