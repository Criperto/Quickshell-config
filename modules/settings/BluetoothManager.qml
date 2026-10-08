// BluetoothManager.qml — gestión completa de Bluetooth para la Config App.
// Toda la lógica de bluetooth/shell.qml adaptada como vista inline (sin ventana propia).

import "."

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import Quickshell.Widgets
import quickshell 1.0

Item {
    id: root

    readonly property BluetoothAdapter adapter: Bluetooth.defaultAdapter
    readonly property bool btAvailable: BluetoothState.available || (Bluetooth.defaultAdapter != null)
    readonly property bool btPowered: BluetoothState.enabled || (adapter ? adapter.enabled : false)
    readonly property bool btPairable: adapter ? adapter.pairable : false
    readonly property bool btDiscoverable: adapter ? adapter.discoverable : false
    readonly property string btAlias: (adapter && adapter.name) ? adapter.name : BluetoothState.adapterName
    property bool isLoading: false
    property bool isScanning: false
    property bool isConnecting: false
    property string connectTarget: ""
    property string statusMsg: ""
    property bool statusOk: true
    property bool aliasEditing: false
    property string pendingMac: ""
    property string pendingName: ""
    property string pendingKey: ""
    property string pendingKind: ""
    property string lastSeenMac: ""
    property string lastSeenName: ""

    function showStatus(msg, ok) {
        statusMsg = msg;
        statusOk = ok;
        statusTimer.restart();
    }

    function parseAgentLine(rawLine) {
        var l = rawLine.replace(/\[[0-9;]*[mGKH]/g, "");
        var devM = l.match(/Device\s+([0-9A-Fa-f:]{17})\s+(.+)$/);
        if (devM) {
            var dn = devM[2].trim();
            if (!/^[A-Z][A-Za-z]+:\s/.test(dn)) {
                lastSeenMac = devM[1].toUpperCase();
                lastSeenName = dn;
            } else {
                lastSeenMac = devM[1].toUpperCase();
            }
        }
        var m;
        if ((m = l.match(/Confirm passkey\s+(\d+)/i))) {
            pendingKind = "confirm";
            pendingKey = m[1];
            pendingMac = lastSeenMac;
            pendingName = lastSeenName;
            return ;
        }
        if (/Authorize (service|connection)/i.test(l)) {
            pendingKind = "authorize";
            pendingKey = "";
            pendingMac = lastSeenMac;
            pendingName = lastSeenName;
            return ;
        }
        if (/Enter PIN code/i.test(l)) {
            pendingKind = "pin";
            pendingKey = "";
            pendingMac = lastSeenMac;
            pendingName = lastSeenName;
            return ;
        }
        if (/Pairing successful|Failed to pair|AuthenticationFailed|AuthenticationCanceled/i.test(l))
            pendingKind = pendingKey = pendingMac = pendingName = "";

    }

    function pairRespondYesNo(yes) {
        if (!agentProc.running)
            return ;

        agentProc.write((yes ? "yes" : "no") + "\n");
        if (yes && pendingMac)
            agentProc.write("trust " + pendingMac + "\n");

        pendingKind = pendingKey = pendingMac = pendingName = "";
    }

    function pairRespondPin(pin) {
        if (!agentProc.running)
            return ;

        agentProc.write(pin + "\n");
        if (pendingMac)
            agentProc.write("trust " + pendingMac + "\n");

        pendingKind = pendingKey = pendingMac = pendingName = "";
    }

    function pairCancel() {
        if (!agentProc.running)
            return ;

        agentProc.write("cancel\n");
        pendingKind = pendingKey = pendingMac = pendingName = "";
    }

    function setAlias(value) {
        if (setAliasProc.running)
            return ;

        var esc = value.replace(/'/g, "'\\''");
        setAliasProc.command = ["/bin/sh", "-c", "bluetoothctl system-alias '" + esc + "' 2>&1"];
        setAliasProc.running = true;
        root.aliasEditing = false;
    }

    // ── Acciones nativas ─────────────────────────────────────────────────────
    function togglePairable() {
        if (root.adapter)
            root.adapter.pairable = !root.adapter.pairable;

    }

    function toggleDiscoverable() {
        if (root.adapter)
            root.adapter.discoverable = !root.adapter.discoverable;

    }

    function tryConnect(device) {
        if (!device)
            return ;

        root.connectTarget = device.name;
        root.isConnecting = true;
        device.connect();
    }

    function tryDisconnect(device) {
        if (!device)
            return ;

        device.disconnect();
    }

    function tryRemove(device) {
        if (!device)
            return ;

        device.forget();
        root.showStatus(I18n.t("config.bluetooth.device_removed", "Dispositivo eliminado."), true);
    }

    function tryPair(device) {
        if (!device)
            return ;

        device.trusted = true;
        device.pair();
    }

    function startScan() {
        if (!root.adapter || root.adapter.discovering)
            return ;

        root.adapter.discovering = true;
        root.isScanning = true;
        scanStopTimer.start();
    }

    // ── Monitor de conexiones nativas ────────────────────────────────────────
    function _resetConnectingState() {
        root.isConnecting = false;
        root.connectTarget = "";
    }

    Component.onCompleted: console.log("[BT] Manager: adapter=", root.adapter, "avail=", root.btAvailable, "powered=", root.btPowered)
    onAdapterChanged: console.log("[BT] Manager: defaultAdapter changed:", Bluetooth.defaultAdapter)
    onBtPoweredChanged: {
        if (!root.btPowered && root.adapter)
            root.adapter.discovering = false;

    }

    Timer {
        id: statusTimer

        interval: 4000
        repeat: false
        onTriggered: root.statusMsg = ""
    }

    // ── Agent de pairing (CONSERVADO — no disponible en API nativa v0.2.1) ────
    Process {
        id: agentProc

        command: ["bluetoothctl"]
        stdinEnabled: true
        running: root.btPowered && root.btAvailable
        onRunningChanged: {
            if (running) {
                agentProc.write("agent KeyboardDisplay\n");
                agentProc.write("default-agent\n");
            }
        }

        stdout: SplitParser {
            onRead: (line) => {
                return root.parseAgentLine(line);
            }
        }

    }

    // ── Alias del adaptador (CONSERVADO — read-only en API nativa v0.2.1) ────
    Process {
        id: setAliasProc

        command: ["/bin/sh", "-c", "echo"]
        running: false
    }

    // ── Escaneo nativo ───────────────────────────────────────────────────────
    Timer {
        id: scanStopTimer

        interval: 25000
        repeat: false
        onTriggered: {
            if (root.adapter)
                root.adapter.discovering = false;

        }
    }

    Connections {
        function onDiscoveringChanged() {
            root.isScanning = root.adapter ? root.adapter.discovering : false;
        }

        target: root.adapter
    }

    Repeater {
        id: stateWatcher

        model: root.adapter ? root.adapter.devices : null

        delegate: Item {
            required property BluetoothDevice modelData
            readonly property BluetoothDevice _dev: modelData

            Connections {
                function onStateChanged() {
                    if (_dev.state === BluetoothDeviceState.Connected) {
                        if (root.isConnecting && root.connectTarget === _dev.name)
                            root._resetConnectingState();

                        if (root.connectTarget === _dev.name)
                            root.connectTarget = "";

                    }
                    if (root.isConnecting && root.connectTarget !== "" && _dev.name === root.connectTarget && _dev.state === BluetoothDeviceState.Disconnected) {
                        root._resetConnectingState();
                        root.showStatus(I18n.t("config.bluetooth.connect_error", "No se pudo conectar al dispositivo."), false);
                    }
                }

                target: _dev
            }

        }

    }

    // ── UI Layout ─────────────────────────────────────────────────────────────
    Flickable {
        anchors.fill: parent
        contentHeight: mainCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: mainCol

            x: 10

            width: parent.width - 22
            spacing: 12

            // ── Header ────────────────────────────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 2
                spacing: 4

                Text {
                    text: I18n.t("config.bluetooth.title", "Bluetooth")
                    color: Theme.text
                    font.pixelSize: 22
                    font.bold: true
                    font.family: Theme.fontFamilyDisplay
                }

                Text {
                    text: I18n.t("config.bluetooth.subtitle", "Gestión de dispositivos Bluetooth")
                    color: Theme.muted
                    font.pixelSize: 12
                    font.family: Theme.fontFamily
                }

            }

            // Status notification bar (under header, dynamic spacing)
            Rectangle {
                visible: root.statusMsg !== ""
                Layout.fillWidth: true
                implicitHeight: statusRow.implicitHeight + 12
                radius: 8
                color: root.statusOk ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.15) : Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.15)
                border.color: root.statusOk ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.35) : Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.35)
                border.width: 1

                RowLayout {
                    id: statusRow

                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 8

                    Image {
                        width: 14
                        height: 14
                        Layout.alignment: Qt.AlignVCenter
                        sourceSize: Qt.size(14, 14)
                        source: Theme.iconsPath + (root.statusOk ? "bluetooth.svg" : "alert.svg")
                        layer.enabled: true

                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: root.statusOk ? Theme.success : Theme.warning
                        }

                    }

                    Text {
                        text: root.statusMsg
                        color: root.statusOk ? Theme.success : Theme.warning
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap

                        font {
                            pixelSize: 11
                            bold: true
                            family: Theme.fontFamily
                        }

                    }

                }

            }

            // ── Sección 1: Estado de Bluetooth (Suelto) ──────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    Layout.bottomMargin: 4
                    spacing: 12

                    Image {
                        Layout.alignment: Qt.AlignVCenter
                        width: 20
                        height: 20
                        source: Theme.iconsPath + (root.btPowered ? "bluetooth.svg" : "bluetooth-off.svg")
                        sourceSize: Qt.size(20, 20)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: root.btPowered ? Theme.accent : Theme.muted
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            text: I18n.t("config.bluetooth.title", "Bluetooth")
                            color: Theme.text
                            font {
                                pixelSize: 13
                                bold: true
                                family: Theme.fontFamily
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: !root.btAvailable
                                ? I18n.t("config.bluetooth.unavailable", "no disponible")
                                : root.btPowered
                                    ? I18n.t("config.bluetooth.enabled", "encendido")
                                    : I18n.t("config.bluetooth.disabled", "apagado")
                            color: root.btPowered ? Theme.accent : Theme.muted
                            font {
                                pixelSize: 11
                                family: Theme.fontFamily
                            }
                        }
                    }

                    FormSwitch {
                        Layout.alignment: Qt.AlignVCenter
                        checked: root.btPowered
                        enabled: root.btAvailable
                        onToggled: {
                            BluetoothState.togglePower();
                        }
                    }
                }

                // Mensaje informativo cuando Bluetooth está apagado
                Text {
                    visible: !root.btPowered || !root.btAvailable
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    Layout.bottomMargin: 4
                    text: !root.btAvailable
                        ? I18n.t("config.bluetooth.no_adapter_desc", "No se encontró ningún hardware compatible.")
                        : I18n.t("config.bluetooth.power_off_desc", "Activá el switch para gestionar dispositivos.")
                    color: Theme.muted
                    font {
                        pixelSize: 11
                        family: Theme.fontFamily
                    }
                }
            }

            Separator { visible: root.btAvailable && root.btPowered }

            // ══════════════════════════════════════════════════════════════════
            // SECCIÓN 2: CONFIGURACIÓN DEL ADAPTADOR (SUELTO)
            // ══════════════════════════════════════════════════════════════════
            ColumnLayout {
                visible: root.btAvailable && root.btPowered
                Layout.fillWidth: true
                spacing: 8

                // Cabecera de sección
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Image {
                        width: 14
                        height: 14
                        source: Theme.iconsPath + "settings.svg"
                        sourceSize: Qt.size(14, 14)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: Theme.muted
                        }
                    }

                    Text {
                        text: I18n.t("config.bluetooth.adapter_section", "Adaptador").toUpperCase()
                        color: Theme.muted
                        font {
                            pixelSize: 10
                            bold: true
                            letterSpacing: 1.2
                            family: Theme.fontFamily
                        }
                    }
                }

                // Fila de Alias
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Text {
                        text: I18n.t("config.bluetooth.alias_label", "Alias del dispositivo")
                        color: Theme.muted
                        font {
                            pixelSize: 11
                            bold: true
                            family: Theme.fontFamily
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 32
                            radius: 8
                            color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 0.9)
                            border.color: aliasInput.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                            border.width: 1

                            TextInput {
                                id: aliasInput
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                verticalAlignment: TextInput.AlignVCenter
                                text: root.btAlias
                                color: Theme.text
                                selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                                selectedTextColor: Theme.text
                                clip: true
                                onActiveFocusChanged: root.aliasEditing = activeFocus
                                onAccepted: {
                                    if (text !== root.btAlias)
                                        root.setAlias(text);
                                    focus = false;
                                }
                                Keys.onEscapePressed: {
                                    text = root.btAlias;
                                    focus = false;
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

                            Behavior on border.color {
                                ColorAnimation { duration: 120 }
                            }
                        }

                        ActionButton {
                            visible: aliasInput.activeFocus && aliasInput.text !== root.btAlias
                            text: I18n.t("config.bluetooth.save", "Guardar")
                            btnColor: Theme.success
                            implicitHeight: 32
                            fontSize: 11
                            onClicked: root.setAlias(aliasInput.text)
                        }
                    }
                }

                // Toggles: Pairable & Discoverable
                FormRow {
                    title: I18n.t("config.bluetooth.pairable", "Emparejable")
                    comment: I18n.t("config.bluetooth.pairable_desc", "Permitir nuevos emparejamientos")

                    FormSwitch {
                        checked: root.btPairable
                        onToggled: root.togglePairable()
                    }
                }

                FormRow {
                    title: I18n.t("config.bluetooth.visible", "Visible")
                    comment: I18n.t("config.bluetooth.visible_desc", "Aparecer en la búsqueda de otros equipos")

                    FormSwitch {
                        checked: root.btDiscoverable
                        onToggled: root.toggleDiscoverable()
                    }
                }
            }

            Separator { visible: root.btAvailable && root.btPowered }

            // ══════════════════════════════════════════════════════════════════
            // SECCIÓN 3: DISPOSITIVOS GUARDADOS (SUELTO)
            // ══════════════════════════════════════════════════════════════════
            ColumnLayout {
                visible: root.btPowered && root.btAvailable
                Layout.fillWidth: true
                spacing: 6

                // Cabecera de sección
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
                        text: I18n.t("config.bluetooth.paired_section", "Dispositivos guardados").toUpperCase()
                        color: Theme.muted
                        font {
                            pixelSize: 10
                            bold: true
                            letterSpacing: 1.2
                            family: Theme.fontFamily
                        }
                    }
                }

                // Estado vacío (sin rectángulos de fondo)
                Text {
                    visible: !root.isLoading && root.adapter && root.adapter.devices.count === 0
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    Layout.bottomMargin: 4
                    horizontalAlignment: Text.AlignHCenter
                    text: I18n.t("config.bluetooth.no_paired", "Sin dispositivos guardados")
                    color: Theme.muted
                    font {
                        pixelSize: 11
                        family: Theme.fontFamily
                    }
                }

                // Lista de dispositivos guardados
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Repeater {
                        id: pairedRepeater
                        model: root.adapter ? root.adapter.devices : null

                        delegate: Loader {
                            required property BluetoothDevice modelData
                            readonly property BluetoothDevice device: modelData

                            active: modelData.paired
                            visible: active
                            Layout.fillWidth: true
                            Layout.preferredHeight: active ? 48 : 0

                            sourceComponent: Component {
                                Rectangle {
                                    id: pairedItem

                                    readonly property bool isThisConnecting: root.isConnecting && root.connectTarget === device.name

                                    Layout.fillWidth: true
                                    implicitHeight: 48
                                    radius: 8
                                    color: {
                                        if (device.connected)
                                            return Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.10);
                                        if (isThisConnecting)
                                            return Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.10);
                                        if (devHov.hovered)
                                            return Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05);
                                        return "transparent";
                                    }

                                    HoverHandler {
                                        id: devHov
                                    }

                                    Rectangle {
                                        visible: device.connected || pairedItem.isThisConnecting
                                        anchors.left: parent.left
                                        anchors.top: parent.top
                                        anchors.bottom: parent.bottom
                                        anchors.leftMargin: 4
                                        anchors.topMargin: 8
                                        anchors.bottomMargin: 8
                                        width: 4
                                        radius: 2
                                        color: device.connected ? Theme.success : Theme.accent
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 8
                                        anchors.topMargin: 6
                                        anchors.bottomMargin: 6
                                        spacing: 10

                                        Image {
                                            width: 18
                                            height: 18
                                            Layout.alignment: Qt.AlignVCenter
                                            source: Theme.getBtDeviceIcon(device)
                                            sourceSize: Qt.size(18, 18)
                                            layer.enabled: true
                                            layer.effect: MultiEffect {
                                                colorization: 1
                                                colorizationColor: device.connected ? Theme.success : Theme.muted
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1

                                            Text {
                                                Layout.fillWidth: true
                                                text: device.name
                                                color: device.connected ? Theme.success : Theme.text
                                                elide: Text.ElideRight
                                                font {
                                                    pixelSize: 13
                                                    bold: device.connected
                                                    family: Theme.fontFamily
                                                }
                                            }

                                            Text {
                                                visible: device.connected || pairedItem.isThisConnecting
                                                text: pairedItem.isThisConnecting
                                                    ? I18n.t("config.bluetooth.connecting", "Conectando…")
                                                    : device.batteryAvailable
                                                        ? I18n.t("config.bluetooth.connected_with_battery", "Conectado · {battery}% batería").replace("{battery}", Math.round(device.battery * 100))
                                                        : I18n.t("config.bluetooth.connected", "Conectado")
                                                color: pairedItem.isThisConnecting ? Theme.warning : Theme.muted
                                                font {
                                                    pixelSize: 10
                                                    family: Theme.fontFamily
                                                }
                                            }
                                        }

                                        // Botón Desconectar
                                        ActionButton {
                                            visible: device.connected
                                            Layout.alignment: Qt.AlignVCenter
                                            text: I18n.t("config.wifi.disconnect", "Desconectar")
                                            btnColor: Theme.muted
                                            implicitHeight: 26
                                            fontSize: 10
                                            onClicked: root.tryDisconnect(device)
                                        }

                                        // Botón Olvidar
                                        ActionButton {
                                            visible: !device.connected && !pairedItem.isThisConnecting
                                            Layout.alignment: Qt.AlignVCenter
                                            text: I18n.t("config.bluetooth.forget", "Olvidar")
                                            btnColor: Theme.warning
                                            implicitHeight: 26
                                            fontSize: 10
                                            onClicked: root.tryRemove(device)
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.NoButton
                                        cursorShape: !device.connected && !root.isConnecting ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    }

                                    TapHandler {
                                        onTapped: {
                                            if (root.isConnecting || device.connected)
                                                return;
                                            root.tryConnect(device);
                                        }
                                    }

                                    Behavior on color {
                                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                        ColorAnimation { duration: 80 }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Separator { visible: root.btAvailable && root.btPowered }

            // ══════════════════════════════════════════════════════════════════
            // SECCIÓN 4: DISPOSITIVOS CERCANOS (SUELTO)
            // ══════════════════════════════════════════════════════════════════
            ColumnLayout {
                visible: root.btPowered && root.btAvailable
                Layout.fillWidth: true
                spacing: 6

                // Cabecera de sección
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Image {
                        width: 14
                        height: 14
                        source: Theme.iconsPath + "refresh.svg"
                        sourceSize: Qt.size(14, 14)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: Theme.muted
                        }
                    }

                    Text {
                        text: I18n.t("config.bluetooth.nearby_section", "Dispositivos cercanos").toUpperCase()
                        color: Theme.muted
                        font {
                            pixelSize: 10
                            bold: true
                            letterSpacing: 1.2
                            family: Theme.fontFamily
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    // Botón Buscar
                    Rectangle {
                        implicitWidth: scanRow.implicitWidth + 24
                        implicitHeight: 28
                        radius: 8
                        color: scanMa.pressed && !root.isScanning
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.15), 0.60)
                            : scanHov.hovered && !root.isScanning
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42)
                                : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                        scale: scanMa.pressed && !root.isScanning ? 0.94 : 1.0

                        HoverHandler {
                            id: scanHov
                        }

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
                                    running: root.isScanning
                                    onStopped: scanIcon.rotation = 0
                                }

                                layer.effect: MultiEffect {
                                    colorization: 1
                                    colorizationColor: Theme.accent
                                }
                            }

                            Text {
                                text: root.isScanning
                                    ? I18n.t("config.bluetooth.searching", "Buscando…")
                                    : I18n.t("config.bluetooth.search", "Buscar")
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
                            cursorShape: !root.isScanning ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                if (!root.isScanning && root.adapter && !root.adapter.discovering)
                                    root.startScan();
                            }
                        }

                        Behavior on color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 80 }
                        }
                        Behavior on scale {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 80; easing.type: Easing.OutCubic }
                        }
                    }
                }

                // Estado vacío de escaneo
                Text {
                    visible: !root.isScanning && (!root.adapter || root.adapter.devices.count === 0)
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    Layout.bottomMargin: 4
                    horizontalAlignment: Text.AlignHCenter
                    text: I18n.t("config.bluetooth.no_paired_desc", "Buscá nuevos dispositivos cercanos.")
                    color: Theme.muted
                    font {
                        pixelSize: 11
                        family: Theme.fontFamily
                    }
                }

                // Lista de dispositivos escaneados
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Repeater {
                        model: root.adapter ? root.adapter.devices : null

                        delegate: Loader {
                            required property BluetoothDevice modelData
                            readonly property BluetoothDevice device: modelData

                            active: !modelData.paired && root.isScanning
                            visible: active
                            Layout.fillWidth: true
                            Layout.preferredHeight: active ? 46 : 0

                            sourceComponent: Component {
                                Rectangle {
                                    id: nearbyItem

                                    readonly property bool isThisPairing: device.pairing

                                    Layout.fillWidth: true
                                    implicitHeight: 46
                                    radius: 8
                                    color: isThisPairing
                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.10)
                                        : nearHov.hovered
                                            ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                                            : "transparent"

                                    HoverHandler {
                                        id: nearHov
                                    }

                                    Rectangle {
                                        visible: nearbyItem.isThisPairing
                                        anchors.left: parent.left
                                        anchors.top: parent.top
                                        anchors.bottom: parent.bottom
                                        anchors.leftMargin: 4
                                        anchors.topMargin: 8
                                        anchors.bottomMargin: 8
                                        width: 4
                                        radius: 2
                                        color: Theme.accent
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 8
                                        anchors.topMargin: 6
                                        anchors.bottomMargin: 6
                                        spacing: 10

                                        Image {
                                            width: 18
                                            height: 18
                                            Layout.alignment: Qt.AlignVCenter
                                            source: Theme.getBtDeviceIcon(device)
                                            sourceSize: Qt.size(18, 18)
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
                                                Layout.fillWidth: true
                                                text: device.name !== "" ? device.name : device.address
                                                color: Theme.text
                                                elide: Text.ElideRight
                                                font {
                                                    pixelSize: 13
                                                    family: Theme.fontFamily
                                                }
                                            }

                                            Text {
                                                visible: device.name === ""
                                                text: device.address
                                                color: Theme.muted
                                                elide: Text.ElideRight
                                                font {
                                                    pixelSize: 10
                                                    family: Theme.fontFamilyMonospace
                                                }
                                            }
                                        }

                                        // Botón Parear
                                        ActionButton {
                                            Layout.alignment: Qt.AlignVCenter
                                            text: nearbyItem.isThisPairing
                                                ? I18n.t("config.bluetooth.pairing", "Pareando…")
                                                : device.pairing
                                                    ? I18n.t("config.bluetooth.wait", "Esperá…")
                                                    : I18n.t("config.bluetooth.pair", "Parear")
                                            btnColor: Theme.success
                                            implicitHeight: 28
                                            fontSize: 10
                                            active: !device.pairing && !nearbyItem.isThisPairing
                                            onClicked: {
                                                if (!device.pairing)
                                                    root.tryPair(device);
                                            }
                                        }
                                    }

                                    Behavior on color {
                                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                        ColorAnimation { duration: 80 }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Item {
                implicitHeight: 4
            }

        }
        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            visible: !Theme.hideScrollbars && (size < 1)

            contentItem: Rectangle {
                implicitWidth: 4
                radius: 2
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
            }

        }

    }

    // ── Modal de emparejamiento entrante ──────────────────────────────────────
    Rectangle {
        anchors.fill: parent
        visible: root.pendingKind !== ""
        radius: 20
        z: 100
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.88)

        MouseArea {
            anchors.fill: parent
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 22
            spacing: 12

            Item {
                Layout.fillHeight: true
                Layout.preferredHeight: 8
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Image {
                    width: 22
                    height: 22
                    Layout.alignment: Qt.AlignVCenter
                    source: Theme.iconsPath + "bluetooth.svg"
                    sourceSize: Qt.size(22, 22)
                    layer.enabled: true

                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: Theme.accent
                    }

                }

                Text {
                    text: I18n.t("config.bluetooth.pairing_request", "Solicitud de emparejamiento")
                    color: Theme.text
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap

                    font {
                        pixelSize: 15
                        bold: true
                        family: Theme.fontFamilyDisplay
                    }

                }

            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    text: root.pendingName !== "" ? root.pendingName : root.pendingMac
                    color: Theme.text
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap

                    font {
                        pixelSize: 13
                        bold: true
                        family: Theme.fontFamily
                    }

                }

                Text {
                    visible: root.pendingMac !== ""
                    text: root.pendingMac
                    color: Theme.muted
                    Layout.fillWidth: true

                    font {
                        pixelSize: 10
                        family: Theme.fontFamilyMonospace
                    }

                }

            }

            Rectangle {
                visible: root.pendingKind === "confirm"
                Layout.fillWidth: true
                implicitHeight: 64
                radius: 12
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.2)
                border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
                border.width: 1

                Text {
                    anchors.centerIn: parent
                    text: root.pendingKey
                    color: Theme.accent

                    font {
                        pixelSize: 28
                        bold: true
                        family: Theme.fontFamilyDisplay
                        letterSpacing: 6
                    }

                }

            }

            Text {
                visible: root.pendingKind === "confirm"
                text: I18n.t("config.bluetooth.verify_code_help", "Verificá que el código coincida con el del otro dispositivo antes de aceptar.")
                color: Theme.muted
                Layout.fillWidth: true
                wrapMode: Text.WordWrap

                font {
                    pixelSize: 11
                    family: Theme.fontFamily
                }

            }

            Text {
                visible: root.pendingKind === "authorize"
                text: I18n.t("config.bluetooth.allow_connection_question", "¿Permitir la conexión de este dispositivo?")
                color: Theme.text
                Layout.fillWidth: true
                wrapMode: Text.WordWrap

                font {
                    pixelSize: 13
                    family: Theme.fontFamily
                }

            }

            Rectangle {
                visible: root.pendingKind === "pin"
                Layout.fillWidth: true
                implicitHeight: 44
                radius: 10
                color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 1)
                border.color: pinInput.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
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
                    id: pinInput

                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    verticalAlignment: TextInput.AlignVCenter
                    horizontalAlignment: TextInput.AlignHCenter
                    color: Theme.accent
                    selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                    selectedTextColor: Theme.text
                    inputMethodHints: Qt.ImhDigitsOnly
                    onAccepted: root.pairRespondPin(text)

                    font {
                        pixelSize: 22
                        bold: true
                        family: Theme.fontFamilyDisplay
                        letterSpacing: 6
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
                    ColorAnimation {
                        duration: 120
                    }

                }

            }

            Item {
                Layout.fillHeight: true
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 38
                    radius: 10
                    color: cancelMa.pressed ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Math.min(1, Theme.warning.hsvValue + 0.15), 0.6) : cancelHov.containsMouse ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.42) : Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.28)
                    scale: cancelMa.pressed ? 0.94 : 1

                    HoverHandler {
                        id: cancelHov
                    }

                    Text {
                        anchors.centerIn: parent
                        text: I18n.t("config.bluetooth.cancel", "Cancelar")
                        color: Theme.warning

                        font {
                            pixelSize: 12
                            bold: true
                            family: Theme.fontFamily
                        }

                    }

                    MouseArea {
                        id: cancelMa

                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.pairCancel()
                    }

                    Behavior on color {
                        ColorAnimation {
                            duration: 80
                        }

                    }

                    Behavior on scale {
                        NumberAnimation {
                            duration: 80
                            easing.type: Easing.OutCubic
                        }

                    }

                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 38
                    radius: 10
                    color: okMa.pressed ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Math.min(1, Theme.success.hsvValue + 0.18), 0.65) : okHov.containsMouse ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.45) : Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.28)
                    scale: okMa.pressed ? 0.94 : 1

                    HoverHandler {
                        id: okHov
                    }

                    Text {
                        anchors.centerIn: parent
                        text: root.pendingKind === "pin" ? I18n.t("config.bluetooth.send_pin", "Enviar PIN") : I18n.t("config.bluetooth.accept", "Aceptar")
                        color: Theme.success

                        font {
                            pixelSize: 12
                            bold: true
                            family: Theme.fontFamily
                        }

                    }

                    MouseArea {
                        id: okMa

                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.pendingKind === "pin")
                                root.pairRespondPin(pinInput.text);
                            else
                                root.pairRespondYesNo(true);
                        }
                    }

                    Behavior on color {
                        ColorAnimation {
                            duration: 80
                        }

                    }

                    Behavior on scale {
                        NumberAnimation {
                            duration: 80
                            easing.type: Easing.OutCubic
                        }

                    }

                }

            }

        }

    }

    // ── Local Components ──────────────────────────────────────────────────


    component Separator: Rectangle {
        Layout.fillWidth: true
        height: 1
        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07)
        Layout.topMargin: 4
        Layout.bottomMargin: 4
    }

    component ActionButton: Rectangle {
        id: btn
        property string text: ""
        property string iconSource: ""
        property color btnColor: Theme.accent
        property color textColor: btnColor
        property int fontSize: 11
        property bool active: true
        signal clicked()

        implicitWidth: btnRow.implicitWidth + (btn.implicitHeight >= 30 ? 24 : 18)
        implicitHeight: 30
        radius: 8
        color: !btn.active
            ? Qt.hsva(btnColor.hsvHue, btnColor.hsvSaturation, btnColor.hsvValue, 0.12)
            : btnMa.pressed
                ? Qt.hsva(btnColor.hsvHue, btnColor.hsvSaturation, Math.min(1, btnColor.hsvValue + 0.15), 0.60)
                : btnHov.hovered
                    ? Qt.hsva(btnColor.hsvHue, btnColor.hsvSaturation, btnColor.hsvValue, 0.42)
                    : Qt.hsva(btnColor.hsvHue, btnColor.hsvSaturation, btnColor.hsvValue, 0.28)
        scale: (btn.active && btnMa.pressed) ? 0.94 : 1.0

        Behavior on color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 80 }
        }
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 80; easing.type: Easing.OutCubic }
        }

        HoverHandler { id: btnHov }

        RowLayout {
            id: btnRow
            anchors.centerIn: parent
            spacing: 5

            Loader {
                active: btn.iconSource !== ""
                visible: active
                sourceComponent: Component {
                    Image {
                        width: 13
                        height: 13
                        sourceSize: Qt.size(13, 13)
                        source: btn.iconSource
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: btn.textColor
                        }
                    }
                }
            }

            Text {
                text: btn.text
                color: btn.textColor
                font {
                    pixelSize: btn.fontSize
                    bold: true
                    family: Theme.fontFamily
                }
            }
        }

        MouseArea {
            id: btnMa
            anchors.fill: parent
            cursorShape: btn.active ? Qt.PointingHandCursor : Qt.ArrowCursor
            enabled: btn.active
            onClicked: btn.clicked()
        }
    }

    component FormRow: Item {
        id: row

        property string title: ""
        property string comment: ""
        property bool active: true
        default property alias content: rowContent.data

        Layout.fillWidth: true
        implicitHeight: comment !== "" ? 44 : 36
        opacity: active ? 1 : 0.45

        RowLayout {
            anchors.fill: parent
            spacing: 10

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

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
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation {
                    duration: 180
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
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 180 }
        }
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
