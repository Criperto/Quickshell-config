import "."
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

ColumnLayout {
    id: ethRoot

    required property ListModel wiredModel
    property var contextMenu: null

    readonly property bool ethAvailable: WifiState.ethernetAvailable
    readonly property bool ethConnected: WifiState.ethernetConnected
    readonly property string ethState: WifiState.ethernetState
    readonly property string ethDevice: WifiState.ethernetDevice
    readonly property string ethConnection: WifiState.ethernetConnection
    readonly property string ethUuid: WifiState.ethernetUuid
    readonly property bool ethUnplugged: ethAvailable && ethState === "unavailable"
    readonly property bool ethConnecting: ethAvailable && ethState.indexOf("connecting") === 0

    // Detalles L2/L3 de la interfaz cableada
    property string macAddress: ""
    property string mtu: ""
    property string nmSpeed: ""
    property string ipv4Text: ""
    property string ipv4Gateway: ""
    property string ipv6Text: ""
    property string ipv6Gateway: ""
    property string dnsText: ""
    property string sysSpeedText: ""
    property string sysDuplexText: ""
    property string _detailBuf: ""
    property string _lastErrOut: ""

    property bool showNewProfileForm: false
    property string activeActionUuid: ""

    signal statusMessage(string msg, bool ok)
    signal openIpModal(string uuid, string name, string iface, bool isActive, var originItem)
    signal refreshRequested()

    readonly property string formattedSpeed: {
        if (!ethRoot.ethConnected) return "—";
        var n = parseInt(ethRoot.sysSpeedText.trim(), 10);
        if (!isNaN(n) && n > 0) {
            var d = ethRoot.sysDuplexText.trim().toLowerCase();
            var dSuffix = d === "full" ? " (Full)" : (d === "half" ? " (Half)" : "");
            return n + " Mb/s" + dSuffix;
        }
        var sp = ethRoot.nmSpeed.trim();
        if (sp !== "" && sp.toLowerCase() !== "unknown") return sp;
        return "—";
    }

    function refreshDetails() {
        if (!ethRoot.visible || !ethRoot.ethAvailable || ethRoot.ethDevice === "") {
            _clearDetails();
            return;
        }
        detailRefreshTimer.restart();
    }

    function _clearDetails() {
        ethRoot.macAddress = "";
        ethRoot.mtu = "";
        ethRoot.nmSpeed = "";
        ethRoot.ipv4Text = "";
        ethRoot.ipv4Gateway = "";
        ethRoot.ipv6Text = "";
        ethRoot.ipv6Gateway = "";
        ethRoot.dnsText = "";
    }

    function _runDevShow() {
        if (!ethRoot.visible || !ethRoot.ethAvailable || ethRoot.ethDevice === "") return;
        ethDetailProc.running = false;
        ethDetailProc.command = [
            "env", "LC_ALL=C.UTF-8", "nmcli", "-t", "-e", "no",
            "-f", "GENERAL.HWADDR,GENERAL.MTU,CAPABILITIES.SPEED,IP4.ADDRESS,IP4.GATEWAY,IP4.DNS,IP6.ADDRESS,IP6.GATEWAY,IP6.DNS",
            "dev", "show", ethRoot.ethDevice
        ];
        ethDetailProc.running = true;
        if (ethRoot.ethConnected) {
            speedFile.reload();
            duplexFile.reload();
        }
    }

    function _parseDevShow(raw) {
        var lines = (raw || "").split("\n");
        var v4Addrs = [];
        var v6Global = [];
        var v6Link = [];
        var dnsAll = [];
        var dnsSeen = {};
        var mac = "";
        var mtuVal = "";
        var speedVal = "";
        var gw4 = "";
        var gw6 = "";

        for (var i = 0; i < lines.length; i++) {
            var line = lines[i].trim();
            if (line === "") continue;
            var sep = line.indexOf(":");
            if (sep === -1) continue;
            var key = line.slice(0, sep).trim();
            var val = line.slice(sep + 1).trim();
            if (val === "") continue;

            if (key === "GENERAL.HWADDR") mac = val;
            else if (key === "GENERAL.MTU") mtuVal = val;
            else if (key === "CAPABILITIES.SPEED") speedVal = val;
            else if (key.indexOf("IP4.ADDRESS") === 0) v4Addrs.push(val);
            else if (key === "IP4.GATEWAY") gw4 = val;
            else if (key.indexOf("IP4.DNS") === 0 || key.indexOf("IP6.DNS") === 0) {
                if (!dnsSeen[val]) {
                    dnsSeen[val] = true;
                    dnsAll.push(val);
                }
            } else if (key.indexOf("IP6.ADDRESS") === 0) {
                if (val.toLowerCase().indexOf("fe80:") === 0) v6Link.push(val);
                else v6Global.push(val);
            } else if (key === "IP6.GATEWAY") gw6 = val;
        }

        ethRoot.macAddress = mac;
        ethRoot.mtu = mtuVal;
        ethRoot.nmSpeed = speedVal;
        ethRoot.ipv4Text = v4Addrs.join(", ");
        ethRoot.ipv4Gateway = gw4;
        ethRoot.ipv6Text = v6Global.length > 0 ? v6Global.join(", ") : v6Link.join(", ");
        ethRoot.ipv6Gateway = gw6;
        ethRoot.dnsText = dnsAll.join(", ");
    }

    function toggleInterface() {
        if (!ethRoot.ethAvailable || ethRoot.ethDevice === "" || ethRoot.ethUnplugged || ifaceToggleProc.running)
            return;
        var disconnect = ethRoot.ethConnected || ethRoot.ethConnecting;
        ethRoot._lastErrOut = "";
        ifaceToggleProc.command = [
            "env", "LC_ALL=C.UTF-8", "nmcli", "device",
            disconnect ? "disconnect" : "connect",
            ethRoot.ethDevice
        ];
        ifaceToggleProc.running = true;
    }

    function activateProfile(uuid, name) {
        if (!uuid || profileActionProc.running) return;
        ethRoot.activeActionUuid = uuid;
        ethRoot._lastErrOut = "";
        profileActionProc.actionType = "up";
        profileActionProc.targetName = name;
        profileActionProc.command = ["env", "LC_ALL=C.UTF-8", "nmcli", "connection", "up", "uuid", String(uuid)];
        profileActionProc.running = true;
    }

    function cloneProfile(uuid, name) {
        if (!uuid || profileActionProc.running) return;
        var existing = {};
        for (var i = 0; i < ethRoot.wiredModel.count; i++) {
            existing[ethRoot.wiredModel.get(i).name] = true;
        }
        var copyName = "";
        for (var idx = 2; idx < 100; idx++) {
            var candidate = name + " (" + idx + ")";
            if (!existing[candidate]) {
                copyName = candidate;
                break;
            }
        }
        if (copyName === "") copyName = name + " (copia)";

        ethRoot.activeActionUuid = uuid;
        ethRoot._lastErrOut = "";
        profileActionProc.actionType = "clone";
        profileActionProc.targetName = copyName;
        profileActionProc.command = ["env", "LC_ALL=C.UTF-8", "nmcli", "connection", "clone", "uuid", String(uuid), copyName];
        profileActionProc.running = true;
    }

    function deleteProfile(uuid, name) {
        if (!uuid || profileActionProc.running) return;
        ethRoot.activeActionUuid = uuid;
        ethRoot._lastErrOut = "";
        profileActionProc.actionType = "delete";
        profileActionProc.targetName = name;
        profileActionProc.command = ["env", "LC_ALL=C.UTF-8", "nmcli", "connection", "delete", "uuid", String(uuid)];
        profileActionProc.running = true;
    }

    function createNewProfile() {
        var name = newProfileInput.text.trim();
        if (name === "" || profileActionProc.running) return;
        var iface = ethRoot.ethDevice !== "" ? ethRoot.ethDevice : "*";
        ethRoot.activeActionUuid = "__new__";
        ethRoot._lastErrOut = "";
        profileActionProc.actionType = "add";
        profileActionProc.targetName = name;
        profileActionProc.command = [
            "env", "LC_ALL=C.UTF-8", "nmcli", "connection", "add",
            "type", "ethernet",
            "ifname", iface,
            "con-name", name
        ];
        profileActionProc.running = true;
    }

    function _copyDetail(val) {
        if (!val || val === "" || val === "—") return;
        Quickshell.execDetached(["wl-copy", String(val)]);
        ethRoot.statusMessage(I18n.t("common.status.copied", "Copiado al portapapeles."), true);
    }

    function _openActiveIpModal(originItem) {
        if (ethRoot.ethUuid !== "") {
            ethRoot.openIpModal(ethRoot.ethUuid, ethRoot.ethConnection, ethRoot.ethDevice, true, originItem || null);
            return;
        }
        if (ethRoot.wiredModel.count > 0) {
            var first = ethRoot.wiredModel.get(0);
            ethRoot.openIpModal(first.uuid, first.name, first.device || ethRoot.ethDevice, !!first.isActive, originItem || null);
        }
    }

    onVisibleChanged: {
        if (visible) refreshDetails();
    }
    onEthDeviceChanged: refreshDetails()
    onEthConnectedChanged: refreshDetails()
    onEthStateChanged: refreshDetails()
    onEthConnectionChanged: refreshDetails()

    Timer {
        id: detailRefreshTimer
        interval: 120
        repeat: false
        onTriggered: ethRoot._runDevShow()
    }

    FileView {
        id: speedFile
        path: (ethRoot.visible && ethRoot.ethConnected && ethRoot.ethDevice !== "")
            ? ("/sys/class/net/" + ethRoot.ethDevice + "/speed")
            : ""
        preload: true
        onLoaded: ethRoot.sysSpeedText = text()
        onLoadFailed: ethRoot.sysSpeedText = ""
    }

    FileView {
        id: duplexFile
        path: (ethRoot.visible && ethRoot.ethConnected && ethRoot.ethDevice !== "")
            ? ("/sys/class/net/" + ethRoot.ethDevice + "/duplex")
            : ""
        preload: true
        onLoaded: ethRoot.sysDuplexText = text()
        onLoadFailed: ethRoot.sysDuplexText = ""
    }

    Process {
        id: ethDetailProc
        running: false
        onRunningChanged: if (running) ethRoot._detailBuf = ""
        stdout: StdioCollector {
            onStreamFinished: ethRoot._detailBuf = text
        }
        onExited: (code, status) => {
            if (code === 0) ethRoot._parseDevShow(ethRoot._detailBuf);
        }
    }

    Process {
        id: ifaceToggleProc
        running: false
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim() !== "") ethRoot._lastErrOut = text.trim();
            }
        }
        onExited: (code, status) => {
            if (code !== 0) {
                ethRoot.statusMessage(
                    ethRoot._lastErrOut !== ""
                        ? ethRoot._lastErrOut
                        : I18n.t("config.wifi.eth_iface_action_error", "No se pudo cambiar el estado de la interfaz."),
                    false
                );
            }
            ethRoot.refreshRequested();
            ethRoot.refreshDetails();
        }
    }

    Process {
        id: profileActionProc
        property string actionType: ""
        property string targetName: ""
        running: false
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim() !== "") ethRoot._lastErrOut = text.trim();
            }
        }
        onExited: (code, status) => {
            ethRoot.activeActionUuid = "";
            if (code === 0) {
                if (profileActionProc.actionType === "add" || profileActionProc.actionType === "clone") {
                    if (profileActionProc.actionType === "add") {
                        newProfileInput.text = "";
                        ethRoot.showNewProfileForm = false;
                    }
                    ethRoot.statusMessage(
                        I18n.t("config.wifi.eth_profile_created", "Perfil creado: {name}").replace("{name}", profileActionProc.targetName),
                        true
                    );
                } else if (profileActionProc.actionType === "up") {
                    ethRoot.statusMessage(I18n.t("config.wifi.connected", "Conectado."), true);
                } else if (profileActionProc.actionType === "delete") {
                    ethRoot.statusMessage(
                        I18n.t("config.wifi.network_removed", "Red eliminada: {ssid}").replace("{ssid}", profileActionProc.targetName),
                        true
                    );
                }
            } else {
                var fallbackMsg = I18n.t("config.wifi.connect_error", "No se pudo conectar.");
                if (profileActionProc.actionType === "add" || profileActionProc.actionType === "clone") {
                    fallbackMsg = I18n.t("config.wifi.eth_profile_error", "No se pudo crear el perfil.");
                } else if (profileActionProc.actionType === "delete") {
                    fallbackMsg = I18n.t("config.wifi.forget_error", "No se pudo eliminar la red.");
                }
                ethRoot.statusMessage(ethRoot._lastErrOut !== "" ? ethRoot._lastErrOut : fallbackMsg, false);
            }
            ethRoot.refreshRequested();
            ethRoot.refreshDetails();
        }
    }

    Component.onDestruction: {
        detailRefreshTimer.stop();
        ethDetailProc.running = false;
        ifaceToggleProc.running = false;
        profileActionProc.running = false;
    }

    component DetailRow: Rectangle {
        id: dRow
        property string label: ""
        property string value: ""
        readonly property bool canCopy: value !== "" && value !== "—"

        Layout.fillWidth: true
        implicitHeight: 28
        radius: 6
        color: dRow.canCopy && dHov.hovered
            ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
            : "transparent"

        HoverHandler { id: dHov }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 6
            spacing: 8

            Text {
                text: dRow.label
                color: Theme.muted
                Layout.preferredWidth: 118
                elide: Text.ElideRight
                font {
                    pixelSize: 11
                    family: Theme.fontFamily
                }
            }

            Text {
                Layout.fillWidth: true
                text: dRow.value !== "" ? dRow.value : "—"
                color: dRow.value !== "" ? Theme.text : Theme.muted
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignRight
                font {
                    pixelSize: 11
                    family: Theme.fontFamilyMonospace
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: dRow.canCopy ? Qt.PointingHandCursor : Qt.ArrowCursor
            enabled: dRow.canCopy
            onClicked: ethRoot._copyDetail(dRow.value)
        }
    }

    Layout.fillWidth: true
    spacing: 8

    // ── Fila principal Ethernet (estado + IP/DNS + switch conectar/desconectar) ──
    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        Image {
            Layout.alignment: Qt.AlignVCenter
            width: 18
            height: 18
            source: Theme.iconsPath + "ethernet.svg"
            sourceSize: Qt.size(18, 18)
            layer.enabled: true
            layer.effect: MultiEffect {
                colorization: 1
                colorizationColor: ethRoot.ethConnected ? Theme.success : Theme.muted
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 2

            Text {
                Layout.fillWidth: true
                text: ethRoot.ethConnected && ethRoot.ethConnection !== ""
                    ? ethRoot.ethConnection
                    : I18n.t("config.wifi.eth_section", "Ethernet")
                        + (ethRoot.ethDevice !== "" ? " (" + ethRoot.ethDevice + ")" : "")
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
                text: !ethRoot.ethAvailable
                    ? I18n.t("config.wifi.unavailable", "no disponible")
                    : ethRoot.ethConnected
                        ? ((WifiState.hasInternet
                                ? I18n.t("config.wifi.connected", "Conectado")
                                : I18n.t("config.wifi.connected_no_internet", "Conectado sin internet"))
                            + (ethRoot.ethDevice !== "" ? " • " + ethRoot.ethDevice : ""))
                        : ethRoot.ethConnecting
                            ? I18n.t("config.wifi.eth_connecting", "Conectando…")
                            : ethRoot.ethUnplugged
                                ? I18n.t("config.wifi.eth_unplugged", "Cable desenchufado")
                                : I18n.t("config.wifi.eth_disconnected", "Desconectado")
                color: ethRoot.ethConnected
                    ? (WifiState.hasInternet ? Theme.success : Theme.warning)
                    : (ethRoot.ethConnecting ? Theme.warning : Theme.muted)
                elide: Text.ElideRight
                font {
                    pixelSize: 11
                    family: Theme.fontFamily
                }
            }
        }

        NetworkActionButton {
            id: ethIpBtn
            visible: ethRoot.ethUuid !== "" || ethRoot.wiredModel.count > 0
            Layout.alignment: Qt.AlignVCenter
            text: I18n.t("config.wifi.eth_config_ip", "Configurar IP / DNS")
            iconSource: Theme.iconsPath + "settings.svg"
            btnColor: Theme.accent
            implicitHeight: 28
            fontSize: 10
            onClicked: ethRoot._openActiveIpModal(ethIpBtn)
        }

        NetworkSwitch {
            visible: ethRoot.ethAvailable
            Layout.alignment: Qt.AlignVCenter
            checked: ethRoot.ethConnected || ethRoot.ethConnecting
            enabled: ethRoot.ethAvailable && !ethRoot.ethUnplugged && !ifaceToggleProc.running
            onToggled: ethRoot.toggleInterface()
        }
    }

    // ── Detalles técnicos L2/L3 (visibles cuando hay datos o interfaz detectada) ──
    ColumnLayout {
        visible: ethRoot.ethAvailable && (ethRoot.ethConnected || ethRoot.macAddress !== "")
        Layout.fillWidth: true
        spacing: 2

        Text {
            Layout.topMargin: 2
            Layout.bottomMargin: 2
            text: I18n.t("config.wifi.eth_details_title", "Detalles de conexión").toUpperCase()
            color: Theme.muted
            font {
                pixelSize: 10
                bold: true
                family: Theme.fontFamily
                letterSpacing: 1.2
            }
        }

        DetailRow {
            visible: ethRoot.ethConnected && ethRoot.ipv4Text !== ""
            label: I18n.t("config.wifi.eth_ipv4", "IPv4")
            value: ethRoot.ipv4Text
        }

        DetailRow {
            visible: ethRoot.ethConnected && ethRoot.ipv4Gateway !== ""
            label: I18n.t("config.wifi.eth_gateway", "Puerta de enlace") + " IPv4"
            value: ethRoot.ipv4Gateway
        }

        DetailRow {
            visible: ethRoot.ethConnected && ethRoot.ipv6Text !== ""
            label: I18n.t("config.wifi.eth_ipv6", "IPv6")
            value: ethRoot.ipv6Text
        }

        DetailRow {
            visible: ethRoot.ethConnected && ethRoot.ipv6Gateway !== ""
            label: I18n.t("config.wifi.eth_gateway", "Puerta de enlace") + " IPv6"
            value: ethRoot.ipv6Gateway
        }

        DetailRow {
            visible: ethRoot.ethConnected && ethRoot.dnsText !== ""
            label: I18n.t("config.wifi.eth_dns", "DNS activos")
            value: ethRoot.dnsText
        }

        DetailRow {
            visible: ethRoot.macAddress !== ""
            label: I18n.t("config.wifi.eth_mac", "Dirección MAC")
            value: ethRoot.macAddress
        }

        DetailRow {
            visible: ethRoot.ethConnected
            label: I18n.t("config.wifi.eth_speed", "Velocidad")
            value: ethRoot.formattedSpeed + (ethRoot.mtu !== "" ? " • MTU " + ethRoot.mtu : "")
        }
    }

    // ── Perfiles cableados guardados (802-3-ethernet) ─────────────────────────
    ColumnLayout {
        visible: ethRoot.ethAvailable || ethRoot.wiredModel.count > 0
        Layout.fillWidth: true
        Layout.topMargin: 4
        spacing: 6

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
                text: (I18n.t("config.wifi.eth_profiles_title", "Perfiles cableados")
                    + " (" + ethRoot.wiredModel.count + ")").toUpperCase()
                color: Theme.muted
                font {
                    pixelSize: 10
                    bold: true
                    family: Theme.fontFamily
                    letterSpacing: 1.2
                }
            }

            Item { Layout.fillWidth: true }

            NetworkActionButton {
                text: ethRoot.showNewProfileForm
                    ? I18n.t("config.wifi.cancel", "Cancelar")
                    : I18n.t("config.wifi.eth_new_profile", "Nuevo perfil")
                iconSource: ethRoot.showNewProfileForm ? "" : Theme.iconsPath + "add.svg"
                btnColor: ethRoot.showNewProfileForm ? Theme.color2 : Theme.accent
                subtle: ethRoot.showNewProfileForm
                implicitHeight: 26
                fontSize: 10
                onClicked: {
                    ethRoot.showNewProfileForm = !ethRoot.showNewProfileForm;
                    if (ethRoot.showNewProfileForm) {
                        Qt.callLater(() => { newProfileInput.focusInput(); });
                    }
                }
            }
        }

        // Creación inline de perfil cableado DHCP
        RowLayout {
            visible: ethRoot.showNewProfileForm
            Layout.fillWidth: true
            spacing: 8

            NetworkFieldInput {
                id: newProfileInput
                placeholderText: I18n.t("config.wifi.eth_profile_placeholder", "Nombre del perfil…")
                enabled: !profileActionProc.running
                contextMenu: ethRoot.contextMenu
                onAccepted: ethRoot.createNewProfile()
                onEscaped: ethRoot.showNewProfileForm = false
            }

            NetworkActionButton {
                text: I18n.t("config.wifi.eth_create_btn", "Crear")
                btnColor: Theme.success
                implicitHeight: 28
                fontSize: 10
                active: newProfileInput.text.trim() !== "" && !profileActionProc.running
                onClicked: ethRoot.createNewProfile()
            }
        }

        // Lista de perfiles 802-3-ethernet
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Repeater {
                model: ethRoot.wiredModel

                delegate: Rectangle {
                    id: ethProfItem
                    required property var model
                    readonly property bool isBusy: ethRoot.activeActionUuid === model.uuid

                    Layout.fillWidth: true
                    implicitHeight: 38
                    radius: 8
                    color: ethProfHov.hovered
                        ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                        : "transparent"

                    HoverHandler { id: ethProfHov }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        spacing: 8

                        Image {
                            width: 14
                            height: 14
                            Layout.alignment: Qt.AlignVCenter
                            source: Theme.iconsPath + "ethernet.svg"
                            sourceSize: Qt.size(14, 14)
                            opacity: model.isActive ? 1.0 : 0.65
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1
                                colorizationColor: model.isActive ? Theme.success : Theme.muted
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: model.name
                            color: Theme.text
                            elide: Text.ElideRight
                            font {
                                pixelSize: 12
                                bold: !!model.isActive
                                family: Theme.fontFamily
                            }
                        }

                        // Badge "Activo" (consistente con badge "Guardada")
                        Rectangle {
                            visible: !!model.isActive
                            implicitWidth: activeLbl.implicitWidth + 10
                            implicitHeight: 18
                            radius: 4
                            color: Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.12)
                            border.color: Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.25)
                            border.width: 1

                            Text {
                                id: activeLbl
                                anchors.centerIn: parent
                                text: I18n.t("config.wifi.eth_active_badge", "Activo")
                                color: Theme.success
                                font {
                                    pixelSize: 9
                                    bold: true
                                    family: Theme.fontFamily
                                }
                            }
                        }

                        NetworkActionButton {
                            visible: !model.isActive && ethRoot.ethAvailable && !ethRoot.ethUnplugged
                            Layout.alignment: Qt.AlignVCenter
                            text: I18n.t("config.wifi.connect", "Conectar")
                            btnColor: Theme.success
                            implicitHeight: 26
                            fontSize: 10
                            active: !ethProfItem.isBusy && !profileActionProc.running
                            onClicked: ethRoot.activateProfile(model.uuid, model.name)
                        }

                        NetworkActionButton {
                            id: profIpBtn
                            Layout.alignment: Qt.AlignVCenter
                            text: I18n.t("config.wifi.eth_config_ip_short", "IP / DNS")
                            btnColor: Theme.accent
                            implicitHeight: 26
                            fontSize: 10
                            active: !ethProfItem.isBusy
                            onClicked: ethRoot.openIpModal(
                                model.uuid,
                                model.name,
                                model.device || ethRoot.ethDevice,
                                !!model.isActive,
                                profIpBtn
                            )
                        }

                        NetworkActionButton {
                            Layout.alignment: Qt.AlignVCenter
                            text: I18n.t("config.wifi.eth_clone_btn", "Duplicar")
                            btnColor: Theme.color2
                            subtle: true
                            implicitHeight: 26
                            fontSize: 10
                            active: !ethProfItem.isBusy && !profileActionProc.running
                            onClicked: ethRoot.cloneProfile(model.uuid, model.name)
                        }

                        NetworkActionButton {
                            visible: ethRoot.wiredModel.count > 1 && !model.isActive
                            Layout.alignment: Qt.AlignVCenter
                            text: I18n.t("config.wifi.forget", "Olvidar")
                            btnColor: Theme.warning
                            implicitHeight: 26
                            fontSize: 10
                            active: !ethProfItem.isBusy && !profileActionProc.running
                            onClicked: ethRoot.deleteProfile(model.uuid, model.name)
                        }
                    }
                }
            }
        }
    }
}
