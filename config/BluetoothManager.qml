// BluetoothManager.qml — gestión completa de Bluetooth para la Config App.
// Toda la lógica de bluetooth/shell.qml adaptada como vista inline (sin ventana propia).

import "."
import ".."
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Bluetooth

Item {
    id: root

    readonly property BluetoothAdapter adapter: Bluetooth.defaultAdapter

    readonly property bool btAvailable: Bluetooth.defaultAdapter != null
    readonly property bool btPowered:   adapter?.enabled ?? false
    readonly property bool btPairable:  adapter?.pairable ?? false
    readonly property bool btDiscoverable: adapter?.discoverable ?? false
    readonly property string btAlias:   adapter?.name ?? ""

    Component.onCompleted: console.log("[BT] Manager: adapter=", root.adapter, "avail=", root.btAvailable, "powered=", root.btPowered)
    onAdapterChanged: console.log("[BT] Manager: defaultAdapter changed:", Bluetooth.defaultAdapter)

    property bool   isLoading:       false
    property bool   isScanning:      false
    property bool   isConnecting:    false
    property string connectTarget:   ""
    property string statusMsg:       ""
    property bool   statusOk:        true
    property bool   aliasEditing:    false

    property string pendingMac:   ""
    property string pendingName:  ""
    property string pendingKey:   ""
    property string pendingKind:  ""
    property string lastSeenMac:  ""
    property string lastSeenName: ""

    Timer {
        id: statusTimer
        interval: 4000
        repeat: false
        onTriggered: root.statusMsg = ""
    }
    function showStatus(msg, ok) { statusMsg = msg; statusOk = ok; statusTimer.restart() }

    // ── Agent de pairing (CONSERVADO — no disponible en API nativa v0.2.1) ────
    Process {
        id: agentProc
        command: ["bluetoothctl"]
        stdinEnabled: true
        running: root.btPowered && root.btAvailable
        stdout: SplitParser { onRead: line => root.parseAgentLine(line) }
        onRunningChanged: {
            if (running) {
                agentProc.write("agent KeyboardDisplay\n")
                agentProc.write("default-agent\n")
            }
        }
    }

    function parseAgentLine(rawLine) {
        var l = rawLine.replace(/\[[0-9;]*[mGKH]/g, "")
        var devM = l.match(/Device\s+([0-9A-Fa-f:]{17})\s+(.+)$/)
        if (devM) {
            var dn = devM[2].trim()
            if (!/^[A-Z][A-Za-z]+:\s/.test(dn)) { lastSeenMac = devM[1].toUpperCase(); lastSeenName = dn }
            else lastSeenMac = devM[1].toUpperCase()
        }
        var m
        if ((m = l.match(/Confirm passkey\s+(\d+)/i))) {
            pendingKind = "confirm"; pendingKey = m[1]; pendingMac = lastSeenMac; pendingName = lastSeenName; return
        }
        if (/Authorize (service|connection)/i.test(l)) {
            pendingKind = "authorize"; pendingKey = ""; pendingMac = lastSeenMac; pendingName = lastSeenName; return
        }
        if (/Enter PIN code/i.test(l)) {
            pendingKind = "pin"; pendingKey = ""; pendingMac = lastSeenMac; pendingName = lastSeenName; return
        }
        if (/Pairing successful|Failed to pair|AuthenticationFailed|AuthenticationCanceled/i.test(l))
            pendingKind = pendingKey = pendingMac = pendingName = ""
    }

    function pairRespondYesNo(yes) {
        if (!agentProc.running) return
        agentProc.write((yes ? "yes" : "no") + "\n")
        if (yes && pendingMac) agentProc.write("trust " + pendingMac + "\n")
        pendingKind = pendingKey = pendingMac = pendingName = ""
    }
    function pairRespondPin(pin) {
        if (!agentProc.running) return
        agentProc.write(pin + "\n")
        if (pendingMac) agentProc.write("trust " + pendingMac + "\n")
        pendingKind = pendingKey = pendingMac = pendingName = ""
    }
    function pairCancel() {
        if (!agentProc.running) return
        agentProc.write("cancel\n")
        pendingKind = pendingKey = pendingMac = pendingName = ""
    }

    // ── Alias del adaptador (CONSERVADO — read-only en API nativa v0.2.1) ────
    Process {
        id: setAliasProc
        command: ["/bin/sh", "-c", "echo"]
        running: false
    }
    function setAlias(value) {
        if (setAliasProc.running) return
        var esc = value.replace(/'/g, "'\\''")
        setAliasProc.command = ["/bin/sh", "-c", "bluetoothctl system-alias '" + esc + "' 2>&1"]
        setAliasProc.running = true
        root.aliasEditing = false
    }

    // ── Acciones nativas ─────────────────────────────────────────────────────
    function togglePairable() {
        if (root.adapter) root.adapter.pairable = !root.adapter.pairable
    }
    function toggleDiscoverable() {
        if (root.adapter) root.adapter.discoverable = !root.adapter.discoverable
    }

    function tryConnect(device) {
        if (!device) return
        root.connectTarget = device.name
        root.isConnecting = true
        device.connect()
    }

    function tryDisconnect(device) {
        if (!device) return
        device.disconnect()
    }

    function tryRemove(device) {
        if (!device) return
        device.forget()
        root.showStatus(I18n.t("config.bluetooth.device_removed", "Dispositivo eliminado."), true)
    }

    function tryPair(device) {
        if (!device) return
        device.trusted = true
        device.pair()
    }

    // ── Escaneo nativo ───────────────────────────────────────────────────────
    Timer {
        id: scanStopTimer
        interval: 25000
        repeat: false
        onTriggered: { if (root.adapter) root.adapter.discovering = false }
    }

    function startScan() {
        if (!root.adapter || root.adapter.discovering) return
        root.adapter.discovering = true
        root.isScanning = true
        scanStopTimer.start()
    }
    onBtPoweredChanged: {
        if (!root.btPowered && root.adapter)
            root.adapter.discovering = false
    }
    Connections {
        target: root.adapter
        function onDiscoveringChanged() {
            root.isScanning = root.adapter?.discovering ?? false
        }
    }

    // ── Monitor de conexiones nativas ────────────────────────────────────────
    function _resetConnectingState() {
        root.isConnecting = false
        root.connectTarget = ""
    }

    // Escuchar cambios de estado en dispositivos para detectar fin de conexión
    Repeater {
        id: stateWatcher
        model: root.adapter ? root.adapter.devices : null
        delegate: Item {
            required property BluetoothDevice modelData
            readonly property BluetoothDevice _dev: modelData
            Connections {
                target: _dev
                function onStateChanged() {
                    if (_dev.state === BluetoothDeviceState.Connected) {
                        if (root.isConnecting && root.connectTarget === _dev.name)
                            root._resetConnectingState()
                        if (root.connectTarget === _dev.name)
                            root.connectTarget = ""
                    }
                    if (root.isConnecting && root.connectTarget !== ""
                        && _dev.name === root.connectTarget
                        && _dev.state === BluetoothDeviceState.Disconnected) {
                        root._resetConnectingState()
                        root.showStatus(I18n.t("config.bluetooth.connect_error", "No se pudo conectar al dispositivo."), false)
                    }
                }
            }
        }
    }

    // ── UI ────────────────────────────────────────────────────────────────────
    Flickable {
        anchors.fill: parent
        contentHeight: mainCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            visible: size < 1.0
            contentItem: Rectangle {
                implicitWidth: 4
                radius: 2
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
            }
        }

        ColumnLayout {
            id: mainCol
            width: parent.width - 12
            spacing: 6

            // ── Header ────────────────────────────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 4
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

            // ── Power row ────────────────────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Image {
                    width: 20; height: 20
                    Layout.alignment: Qt.AlignVCenter
                    source: Theme.iconsPath + (root.btPowered ? "bluetooth.svg" : "bluetooth-off.svg")
                    sourceSize: Qt.size(20, 20)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: root.btPowered ? Theme.accent : Theme.muted
                    }
                }

                Text {
                    text: I18n.t("config.bluetooth.title", "Bluetooth")
                    color: Theme.text
                    font.family: Theme.fontFamilyDisplay
                    font.pixelSize: 15
                    font.bold: true
                    Layout.fillWidth: true
                }

                Rectangle {
                    implicitWidth: hdrPillTxt.implicitWidth + 14
                    implicitHeight: 18
                    radius: 9
                    color: !root.btAvailable
                        ? Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.18)
                        : root.btPowered
                            ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.22)
                            : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.18)
                    Behavior on color { ColorAnimation { duration: 200 } }
                    Text {
                        id: hdrPillTxt
                        anchors.centerIn: parent
                        text: !root.btAvailable ? I18n.t("config.bluetooth.unavailable", "no disponible") : root.btPowered ? I18n.t("config.bluetooth.enabled", "encendido") : I18n.t("config.bluetooth.disabled", "apagado")
                        color: !root.btAvailable ? Theme.muted : root.btPowered ? Theme.success : Theme.muted
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.bold: true
                    }
                }

                Rectangle {
                    visible: root.btAvailable
                    width: 38; height: 20; radius: 10
                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                    color: root.btPowered
                        ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.75)
                        : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.40)
                    Behavior on color { ColorAnimation { duration: 200 } }
                    Rectangle {
                        width: 14; height: 14; radius: 7
                        color: Theme.text
                        anchors.verticalCenter: parent.verticalCenter
                        x: root.btPowered ? parent.width - width - 3 : 3
                        Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.adapter)
                                root.adapter.enabled = !root.adapter.enabled
                        }
                    }
                }
            }

            // ── Sección adaptador ─────────────────────────────────────────────
            RowLayout {
                visible: root.btAvailable
                Layout.fillWidth: true
                Layout.topMargin: 4
                spacing: 8
                Rectangle {
                    Layout.fillWidth: true; height: 1
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                }
                Text {
                    text: I18n.t("config.bluetooth.adapter_section", "ADAPTADOR")
                    color: Theme.muted
                    font.pixelSize: 9
                    font.family: Theme.fontFamily
                    font.capitalization: Font.AllUppercase
                    font.letterSpacing: 1.5
                }
                Rectangle {
                    Layout.fillWidth: true; height: 1
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                }
            }

            // ── Alias ─────────────────────────────────────────────────────────
            ColumnLayout {
                visible: root.btAvailable
                Layout.fillWidth: true
                spacing: 4
                Text {
                    text: I18n.t("config.bluetooth.alias_label", "Alias del dispositivo")
                    color: Theme.muted
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.capitalization: Font.AllUppercase
                    font.letterSpacing: 0.8
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 32
                        radius: 8
                        color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 1)
                        border.color: aliasInput.activeFocus
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                        border.width: 1
                        Behavior on border.color { ColorAnimation { duration: 120 } }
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
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            onActiveFocusChanged: root.aliasEditing = activeFocus
                            onAccepted: { if (text !== root.btAlias) root.setAlias(text); focus = false }
                            Keys.onEscapePressed: { text = root.btAlias; focus = false }
                            cursorDelegate: Component {
                                Rectangle { width: 3; radius: 1.5; color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65) }
                            }
                        }
                    }
                    Rectangle {
                        visible: aliasInput.activeFocus && aliasInput.text !== root.btAlias
                        implicitWidth: saveLbl.implicitWidth + 20
                        implicitHeight: 32
                        radius: 8
                        color: saveMa.pressed
                            ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Math.min(1, Theme.success.hsvValue + 0.18), 0.65)
                            : saveHov.containsMouse
                                ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.42)
                                : Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.28)
                        scale: saveMa.pressed ? 0.94 : 1
                        Behavior on color { ColorAnimation { duration: 80 } }
                        Behavior on scale { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                        HoverHandler { id: saveHov }
                        Text {
                            id: saveLbl
                            anchors.centerIn: parent
                            text: I18n.t("config.bluetooth.save", "Guardar")
                            color: Theme.success
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.bold: true
                        }
                        MouseArea {
                            id: saveMa
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.setAlias(aliasInput.text)
                        }
                    }
                }
            }

            // ── Toggles Pareable / Visible ────────────────────────────────────
            Rectangle {
                visible: root.btPowered && root.btAvailable
                Layout.fillWidth: true
                implicitHeight: togglesCol.implicitHeight + 16
                radius: 10
                color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 1)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07)
                border.width: 1
                ColumnLayout {
                    id: togglesCol
                    anchors.fill: parent
                    anchors.margins: 8
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 8
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text { text: I18n.t("config.bluetooth.pairable", "Emparejable"); color: Theme.text; font.family: Theme.fontFamily; font.pixelSize: 12 }
                            Text { text: I18n.t("config.bluetooth.pairable_desc", "Permitir nuevos emparejamientos"); color: Theme.muted; font.family: Theme.fontFamily; font.pixelSize: 10 }
                        }
                        Rectangle {
                            width: 38; height: 20; radius: 10
                            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                            color: root.btPairable
                                ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.75)
                                : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.40)
                            Behavior on color { ColorAnimation { duration: 200 } }
                            Rectangle {
                                width: 14; height: 14; radius: 7
                                color: Theme.text
                                anchors.verticalCenter: parent.verticalCenter
                                x: root.btPairable ? parent.width - width - 3 : 3
                                Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.togglePairable() }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text { text: I18n.t("config.bluetooth.visible", "Visible"); color: Theme.text; font.family: Theme.fontFamily; font.pixelSize: 12 }
                            Text { text: I18n.t("config.bluetooth.visible_desc", "Aparecer en la búsqueda de otros equipos"); color: Theme.muted; font.family: Theme.fontFamily; font.pixelSize: 10 }
                        }
                        Rectangle {
                            width: 38; height: 20; radius: 10
                            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                            color: root.btDiscoverable
                                ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.75)
                                : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.40)
                            Behavior on color { ColorAnimation { duration: 200 } }
                            Rectangle {
                                width: 14; height: 14; radius: 7
                                color: Theme.text
                                anchors.verticalCenter: parent.verticalCenter
                                x: root.btDiscoverable ? parent.width - width - 3 : 3
                                Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleDiscoverable() }
                        }
                    }
                }
            }

            // ── Botón Escanear ────────────────────────────────────────────────
            Rectangle {
                visible: root.btPowered && root.btAvailable
                Layout.fillWidth: true
                Layout.topMargin: 4
                implicitHeight: 36
                radius: 10
                color: scanMa.pressed && !root.isScanning
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), 0.65)
                    : scanHov.containsMouse && !root.isScanning
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42)
                        : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                scale: scanMa.pressed && !root.isScanning ? 0.97 : 1
                Behavior on color { ColorAnimation { duration: 80 } }
                Behavior on scale { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                HoverHandler { id: scanHov }
                RowLayout {
                    anchors.centerIn: parent
                    spacing: 8
                    Image {
                        id: scanIcon
                        width: 14; height: 14
                        sourceSize: Qt.size(14, 14)
                        source: Theme.iconsPath + "refresh.svg"
                        layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                        NumberAnimation {
                            target: scanIcon
                            property: "rotation"
                            from: 0; to: 360
                            duration: 900
                            loops: Animation.Infinite
                            running: root.isScanning
                            onStopped: scanIcon.rotation = 0
                        }
                    }
                    Text {
                        text: root.isScanning ? I18n.t("config.bluetooth.searching", "Buscando dispositivos…") : I18n.t("config.bluetooth.search", "Buscar dispositivos cercanos")
                        color: Theme.accent
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.bold: true
                    }
                }
                MouseArea {
                    id: scanMa
                    anchors.fill: parent
                    cursorShape: !root.isScanning ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (!root.isScanning && root.adapter && !root.adapter.discovering)
                            root.startScan()
                    }
                }
            }

            // ── Banner de estado ──────────────────────────────────────────────
            Rectangle {
                visible: root.statusMsg !== ""
                Layout.fillWidth: true
                implicitHeight: statusRow.implicitHeight + 16
                radius: 8
                color: root.statusOk
                    ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.15)
                    : Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.15)
                border.color: root.statusOk
                    ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.35)
                    : Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.35)
                border.width: 1
                RowLayout {
                    id: statusRow
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 10
                    Image {
                        width: 14; height: 14
                        Layout.alignment: Qt.AlignVCenter
                        sourceSize: Qt.size(14, 14)
                        source: Theme.iconsPath + (root.statusOk ? "bluetooth.svg" : "alert.svg")
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: root.statusOk ? Theme.success : Theme.warning
                        }
                    }
                    Text {
                        text: root.statusMsg
                        color: root.statusOk ? Theme.success : Theme.warning
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.bold: true
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                    }
                }
            }

            // ── Empty state BT apagado ────────────────────────────────────────
            Rectangle {
                visible: !root.btPowered || !root.btAvailable
                Layout.fillWidth: true
                Layout.topMargin: 8
                implicitHeight: emptyBtCol.implicitHeight + 32
                radius: 12
                color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 1)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07)
                border.width: 1
                ColumnLayout {
                    id: emptyBtCol
                    anchors.centerIn: parent
                    spacing: 8
                    Image {
                        Layout.alignment: Qt.AlignHCenter
                        width: 32; height: 32
                        source: Theme.iconsPath + "bluetooth-off.svg"
                        sourceSize: Qt.size(32, 32)
                        opacity: 0.30
                        layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: !root.btAvailable ? I18n.t("config.bluetooth.no_adapter", "Sin adaptador Bluetooth") : I18n.t("config.bluetooth.power_off", "Bluetooth apagado")
                        color: Theme.muted
                        opacity: 0.85
                        font.pixelSize: 13
                        font.bold: true
                        font.family: Theme.fontFamily
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: !root.btAvailable ? I18n.t("config.bluetooth.no_adapter_desc", "No se encontró ningún hardware compatible.") : I18n.t("config.bluetooth.power_off_desc", "Activá el switch para gestionar dispositivos.")
                        color: Theme.muted
                        opacity: 0.55
                        font.pixelSize: 11
                        font.family: Theme.fontFamily
                        wrapMode: Text.WordWrap
                        horizontalAlignment: Text.AlignHCenter
                    }
                }
            }

            // ── Sección Guardados ─────────────────────────────────────────────
            RowLayout {
                visible: root.btPowered && root.btAvailable
                Layout.fillWidth: true
                spacing: 8
                Rectangle {
                    Layout.fillWidth: true; height: 1
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                }
                Text {
                    text: I18n.t("config.bluetooth.paired_section", "GUARDADOS")
                    color: Theme.muted
                    font.pixelSize: 9
                    font.family: Theme.fontFamily
                    font.capitalization: Font.AllUppercase
                    font.letterSpacing: 1.5
                }
                Rectangle {
                    Layout.fillWidth: true; height: 1
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                }
            }

            ColumnLayout {
                visible: root.btPowered && root.btAvailable
                Layout.fillWidth: true
                spacing: 2

                Rectangle {
                    visible: !root.isLoading && root.adapter && root.adapter.devices.count === 0
                    Layout.fillWidth: true
                    implicitHeight: emptySaveCol.implicitHeight + 24
                    radius: 10
                    color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 1)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                    border.width: 1
                    ColumnLayout {
                        id: emptySaveCol
                        anchors.centerIn: parent
                        spacing: 4
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: I18n.t("config.bluetooth.no_paired", "Sin dispositivos guardados")
                            color: Theme.muted
                            opacity: 0.75
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.bold: true
                        }
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: I18n.t("config.bluetooth.no_paired_desc", "Buscá nuevos dispositivos abajo.")
                            color: Theme.muted
                            opacity: 0.55
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                        }
                    }
                }

                Repeater {
                    id: pairedRepeater
                    model: root.adapter ? root.adapter.devices : null
                    delegate: Loader {
                        required property BluetoothDevice modelData
                        readonly property BluetoothDevice device: modelData
                        active: modelData.paired
                        visible: active
                        Layout.fillWidth: true
                        Layout.preferredHeight: active ? 52 : 0

                        sourceComponent: Component {
                            Rectangle {
                                id: pairedItem
                                Layout.fillWidth: true
                                implicitHeight: 52
                                radius: 8
                                readonly property bool isThisConnecting: root.isConnecting && root.connectTarget === device.name
                                color: {
                                    if (device.connected) return Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.15)
                                    if (isThisConnecting)  return Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
                                    if (devHov.containsMouse) return Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07)
                                    return "transparent"
                                }
                                Behavior on color { ColorAnimation { duration: 100 } }
                                HoverHandler { id: devHov }
                                Rectangle {
                                    visible: device.connected || pairedItem.isThisConnecting
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    anchors.leftMargin: 4
                                    anchors.topMargin: 8
                                    anchors.bottomMargin: 8
                                    width: 4; radius: 2
                                    color: device.connected ? Theme.success : Theme.accent
                                }
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 8
                                    anchors.topMargin: 7
                                    anchors.bottomMargin: 7
                                    spacing: 10
                                    Image {
                                        width: 20; height: 20
                                        Layout.alignment: Qt.AlignVCenter
                                        source: Quickshell.iconPath(device.icon)
                                        sourceSize: Qt.size(20, 20)
                                        layer.enabled: true
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: device.connected ? Theme.success : Theme.muted
                                        }
                                    }
                                    Column {
                                        Layout.fillWidth: true
                                        spacing: 2
                                        Text {
                                            width: parent.width
                                            text: device.name
                                            color: device.connected ? Theme.success : Theme.text
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 13
                                            font.bold: device.connected
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            visible: device.connected || pairedItem.isThisConnecting
                                            text: pairedItem.isThisConnecting ? I18n.t("config.bluetooth.connecting", "Conectando…")
                                                : device.batteryAvailable ? I18n.t("config.bluetooth.connected_with_battery", "Conectado · {battery}% batería").replace("{battery}", Math.round(device.battery * 100))
                                                : I18n.t("config.bluetooth.connected", "Conectado")
                                            color: pairedItem.isThisConnecting ? Theme.warning : Theme.muted
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 10
                                        }
                                    }
                                    Rectangle {
                                        visible: device.connected
                                        width: 30; height: 30; radius: 6
                                        Layout.alignment: Qt.AlignVCenter
                                        color: discHov.containsMouse
                                            ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.28)
                                            : "transparent"
                                        Behavior on color { ColorAnimation { duration: 100 } }
                                        HoverHandler { id: discHov }
                                        Image {
                                            anchors.centerIn: parent
                                            source: Theme.iconsPath + "close.svg"
                                            width: 16; height: 16
                                            sourceSize: Qt.size(16, 16)
                                            layer.enabled: true
                                            layer.effect: MultiEffect {
                                                colorization: 1.0
                                                colorizationColor: discHov.containsMouse ? Theme.warning : Theme.muted
                                            }
                                        }
                                        MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; cursorShape: Qt.PointingHandCursor }
                                        TapHandler { onTapped: root.tryDisconnect(device) }
                                    }
                                    Rectangle {
                                        visible: !device.connected && !pairedItem.isThisConnecting
                                        Layout.alignment: Qt.AlignVCenter
                                        implicitWidth: rmLabel.implicitWidth + 16
                                        height: 26; radius: 6
                                        color: rmHov.containsMouse
                                            ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.28)
                                            : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.12)
                                        Behavior on color { ColorAnimation { duration: 100 } }
                                        HoverHandler { id: rmHov }
                                        Text {
                                            id: rmLabel
                                            anchors.centerIn: parent
                                            text: I18n.t("config.bluetooth.forget", "Olvidar")
                                            color: rmHov.containsMouse ? Theme.warning : Theme.muted
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 10
                                            font.bold: true
                                            Behavior on color { ColorAnimation { duration: 100 } }
                                        }
                                        MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; cursorShape: Qt.PointingHandCursor }
                                        TapHandler { onTapped: root.tryRemove(device) }
                                    }
                                }
                                MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; cursorShape: !device.connected && !root.isConnecting ? Qt.PointingHandCursor : Qt.ArrowCursor }
                                TapHandler {
                                    onTapped: {
                                        if (root.isConnecting || device.connected) return
                                        root.tryConnect(device)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ── Sección Cercanos ──────────────────────────────────────────────
            RowLayout {
                visible: root.isScanning && root.adapter && root.adapter.devices.count > 0
                Layout.fillWidth: true
                spacing: 8
                Rectangle {
                    Layout.fillWidth: true; height: 1
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                }
                Text {
                    text: I18n.t("config.bluetooth.nearby_section", "CERCANOS")
                    color: Theme.muted
                    font.pixelSize: 9
                    font.family: Theme.fontFamily
                    font.capitalization: Font.AllUppercase
                    font.letterSpacing: 1.5
                }
                Rectangle {
                    Layout.fillWidth: true; height: 1
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                }
            }

            ColumnLayout {
                visible: root.isScanning && root.adapter && root.adapter.devices.count > 0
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
                        Layout.preferredHeight: active ? 48 : 0

                        sourceComponent: Component {
                            Rectangle {
                                id: nearbyItem
                                Layout.fillWidth: true
                                implicitHeight: 48
                                radius: 8
                                readonly property bool isThisPairing: device.pairing
                                color: isThisPairing
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
                                    : nearHov.containsMouse
                                        ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07)
                                        : "transparent"
                                Behavior on color { ColorAnimation { duration: 100 } }
                                HoverHandler { id: nearHov }
                                Rectangle {
                                    visible: nearbyItem.isThisPairing
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    anchors.leftMargin: 4
                                    anchors.topMargin: 8
                                    anchors.bottomMargin: 8
                                    width: 4; radius: 2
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
                                        width: 18; height: 18
                                        Layout.alignment: Qt.AlignVCenter
                                        source: Quickshell.iconPath(device.icon)
                                        sourceSize: Qt.size(18, 18)
                                        layer.enabled: true
                                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                                    }
                                    Column {
                                        Layout.fillWidth: true
                                        spacing: 2
                                        Text {
                                            width: parent.width
                                            text: device.name !== "" ? device.name : device.address
                                            color: Theme.text
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 13
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            visible: device.name === ""
                                            width: parent.width
                                            text: device.address
                                            color: Theme.muted
                                            font.family: "Monospace"
                                            font.pixelSize: 10
                                            elide: Text.ElideRight
                                        }
                                    }
                                    Rectangle {
                                        Layout.alignment: Qt.AlignVCenter
                                        implicitWidth: pairLabel.implicitWidth + 22
                                        implicitHeight: 30
                                        radius: 8
                                        color: pairMa.pressed && !device.pairing
                                            ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Math.min(1, Theme.success.hsvValue + 0.18), 0.65)
                                            : pairHov.containsMouse && !device.pairing
                                                ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.42)
                                                : Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.28)
                                        scale: pairMa.pressed && !device.pairing ? 0.94 : 1
                                        Behavior on color { ColorAnimation { duration: 80 } }
                                        Behavior on scale { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                                        HoverHandler { id: pairHov }
                                        Text {
                                            id: pairLabel
                                            anchors.centerIn: parent
                                            text: nearbyItem.isThisPairing ? I18n.t("config.bluetooth.pairing", "Pareando…") : device.pairing ? I18n.t("config.bluetooth.wait", "Esperá…") : I18n.t("config.bluetooth.pair", "Parear")
                                            color: Theme.success
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 11
                                            font.bold: true
                                        }
                                        MouseArea {
                                            id: pairMa
                                            anchors.fill: parent
                                            cursorShape: device.pairing ? Qt.ArrowCursor : Qt.PointingHandCursor
                                            onClicked: {
                                                if (device.pairing) return
                                                root.tryPair(device)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Item { implicitHeight: 4 }
        }
    }

    // ── Modal de emparejamiento entrante ──────────────────────────────────────
    Rectangle {
        anchors.fill: parent
        visible: root.pendingKind !== ""
        radius: 20
        z: 100
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.88)
        MouseArea { anchors.fill: parent }
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 22
            spacing: 12
            Item { Layout.fillHeight: true; Layout.preferredHeight: 8 }
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Image {
                    width: 22; height: 22
                    Layout.alignment: Qt.AlignVCenter
                    source: Theme.iconsPath + "bluetooth.svg"
                    sourceSize: Qt.size(22, 22)
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                }
                Text {
                    text: I18n.t("config.bluetooth.pairing_request", "Solicitud de emparejamiento")
                    color: Theme.text
                    font.family: Theme.fontFamilyDisplay
                    font.pixelSize: 15
                    font.bold: true
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: root.pendingName !== "" ? root.pendingName : root.pendingMac
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.bold: true
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                }
                Text {
                    visible: root.pendingMac !== ""
                    text: root.pendingMac
                    color: Theme.muted
                    font.family: "Monospace"
                    font.pixelSize: 10
                    Layout.fillWidth: true
                }
            }
            Rectangle {
                visible: root.pendingKind === "confirm"
                Layout.fillWidth: true
                implicitHeight: 64
                radius: 12
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                border.width: 1
                Text {
                    anchors.centerIn: parent
                    text: root.pendingKey
                    color: Theme.accent
                    font.family: Theme.fontFamilyDisplay
                    font.pixelSize: 28
                    font.bold: true
                    font.letterSpacing: 6
                }
            }
            Text {
                visible: root.pendingKind === "confirm"
                text: I18n.t("config.bluetooth.verify_code_help", "Verificá que el código coincida con el del otro dispositivo antes de aceptar.")
                color: Theme.muted
                font.family: Theme.fontFamily
                font.pixelSize: 11
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
            }
            Text {
                visible: root.pendingKind === "authorize"
                text: I18n.t("config.bluetooth.allow_connection_question", "¿Permitir la conexión de este dispositivo?")
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: 13
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
            }
            Rectangle {
                visible: root.pendingKind === "pin"
                Layout.fillWidth: true
                implicitHeight: 44
                radius: 10
                color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 1)
                border.color: pinInput.activeFocus
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                border.width: 1
                Behavior on border.color { ColorAnimation { duration: 120 } }
                TextInput {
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
                    font.family: Theme.fontFamilyDisplay
                    font.pixelSize: 22
                    font.bold: true
                    font.letterSpacing: 6
                    onAccepted: root.pairRespondPin(text)
                    cursorDelegate: Component {
                        Rectangle { width: 3; radius: 1.5; color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65) }
                    }
                }
            }
            Item { Layout.fillHeight: true }
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 38
                    radius: 10
                    color: cancelMa.pressed
                        ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Math.min(1, Theme.warning.hsvValue + 0.15), 0.60)
                        : cancelHov.containsMouse
                            ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.42)
                            : Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.28)
                    scale: cancelMa.pressed ? 0.94 : 1
                    Behavior on color { ColorAnimation { duration: 80 } }
                    Behavior on scale { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                    HoverHandler { id: cancelHov }
                    Text {
                        anchors.centerIn: parent
                        text: I18n.t("config.bluetooth.cancel", "Cancelar")
                        color: Theme.warning
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.bold: true
                    }
                    MouseArea {
                        id: cancelMa
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.pairCancel()
                    }
                }
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 38
                    radius: 10
                    color: okMa.pressed
                        ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Math.min(1, Theme.success.hsvValue + 0.18), 0.65)
                        : okHov.containsMouse
                            ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.45)
                            : Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.28)
                    scale: okMa.pressed ? 0.94 : 1
                    Behavior on color { ColorAnimation { duration: 80 } }
                    Behavior on scale { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                    HoverHandler { id: okHov }
                    Text {
                        anchors.centerIn: parent
                        text: root.pendingKind === "pin" ? I18n.t("config.bluetooth.send_pin", "Enviar PIN") : I18n.t("config.bluetooth.accept", "Aceptar")
                        color: Theme.success
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.bold: true
                    }
                    MouseArea {
                        id: okMa
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.pendingKind === "pin") root.pairRespondPin(pinInput.text)
                            else root.pairRespondYesNo(true)
                        }
                    }
                }
            }
        }
    }
}
