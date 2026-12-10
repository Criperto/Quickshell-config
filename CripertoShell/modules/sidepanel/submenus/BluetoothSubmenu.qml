// BluetoothSubmenu.qml — Vista detallada del menú Bluetooth (SidePanel)

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import CripertoShell 1.0
Item {
    id: root

    property Item panelRoot: null
    property Item morphingCard: null

    readonly property BluetoothAdapter adapter: Bluetooth.defaultAdapter
    readonly property bool btAvailable: BluetoothState.available || (Bluetooth.defaultAdapter != null)
    readonly property bool btEnabled: BluetoothState.enabled || (adapter ? adapter.enabled : false)

    readonly property color contentTextColor: morphingCard ? morphingCard.contentTextColor : Theme.text
    readonly property color activeBtColor: panelRoot ? panelRoot.activeBtColor : Theme.surface

    readonly property var sortedDevices: {
        var nativeList = (root.adapter && root.adapter.devices) ? (root.adapter.devices.values || root.adapter.devices) : []
        if (nativeList && nativeList.length > 0) {
            var arr = []
            for (var i = 0; i < nativeList.length; i++) {
                var d = nativeList[i]
                if (d && d.paired) {
                    arr.push(d)
                }
            }
            arr.sort(function(a, b) {
                var aConn = a.connected ? 1 : 0
                var bConn = b.connected ? 1 : 0
                if (aConn !== bConn) return bConn - aConn
                var aConnecting = (a.state === BluetoothDeviceState.Connecting) ? 1 : 0
                var bConnecting = (b.state === BluetoothDeviceState.Connecting) ? 1 : 0
                if (aConnecting !== bConnecting) return bConnecting - aConnecting
                return (a.name || "").localeCompare(b.name || "")
            })
            if (arr.length > 0) return arr
        }
        return BluetoothState.pairedDevices || []
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        // ENCABEZADO: [chevron-left.svg] [Ícono + Título] [Switch Toggle]
        SubmenuHeader {
            contentColor: root.contentTextColor
            backRadius: 8
            backIconSize: 18
            iconSource: Theme.iconsPath + (root.btEnabled ? "bluetooth.svg" : "bluetooth-off.svg")
            iconSize: 20
            title: I18n.t("applets.bluetooth.title", "Bluetooth")
            titlePixelSize: Theme.fontSizeTitle
            subtitle: {
                if (!root.btAvailable) return I18n.t("applets.bluetooth.state_unavailable", "No disponible")
                var raw = root.btEnabled ? I18n.t("applets.bluetooth.state_on", "Activado") : I18n.t("applets.bluetooth.state_off", "Desactivado")
                return raw.replace(/^[·\s-]+/, "")
            }
            onBackClicked: if (panelRoot) panelRoot.closeBtMenu()

            // Switch ON/OFF
            Rectangle {
                width: 38; height: 22; radius: 11
                color: root.btEnabled
                    ? Qt.rgba(root.contentTextColor.r, root.contentTextColor.g, root.contentTextColor.b, 0.25)
                    : Qt.rgba(root.contentTextColor.r, root.contentTextColor.g, root.contentTextColor.b, 0.16)

                Rectangle {
                    width: 16; height: 16; radius: 8
                    color: root.contentTextColor
                    anchors.verticalCenter: parent.verticalCenter
                    x: root.btEnabled ? parent.width - width - 3 : 3
                    Behavior on x {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        BluetoothState.togglePower()
                    }
                }
            }
        }

        // Contenido principal: lista de dispositivos bt
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Text {
                anchors.centerIn: parent
                width: parent.width - 32
                visible: !root.btEnabled || !root.btAvailable
                text: !root.btAvailable
                    ? I18n.t("applets.bluetooth.no_adapter", "Sin adaptador Bluetooth")
                    : I18n.t("applets.bluetooth.turn_on_hint", "Enciende Bluetooth para ver dispositivos.")
                color: Qt.rgba(root.contentTextColor.r, root.contentTextColor.g, root.contentTextColor.b, 0.72)
                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSubheading }
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
            }

            ScrollView {
                anchors.fill: parent
                visible: root.btEnabled && root.btAvailable
                clip: true

                ScrollBar.vertical: CustomScrollBar {
                    id: sidePanelBtSb
                }

                ColumnLayout {
                    width: parent.width - sidePanelBtSb.reservedSpace
                    spacing: 8

                    Repeater {
                        model: root.sortedDevices

                        delegate: Loader {
                            required property var modelData
                            readonly property var device: modelData
                            active: Boolean(modelData && modelData.paired)
                            visible: active
                            Layout.fillWidth: true
                            Layout.preferredHeight: active ? 44 : 0

                            sourceComponent: Component {
                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 44
                                    radius: 12
                                    clip: true
                                    color: device.connected
                                        ? root.contentTextColor
                                        : (itemHov.hovered ? Qt.rgba(root.contentTextColor.r, root.contentTextColor.g, root.contentTextColor.b, 0.12) : "transparent")
                                    HoverHandler { id: itemHov }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 12
                                        spacing: 10

                                        // Área Clicable Izquierda (Conectar si está desconectado)
                                        Item {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true

                                            RowLayout {
                                                anchors.fill: parent
                                                spacing: 10

                                                Image {
                                                    width: 18; height: 18
                                                    Layout.alignment: Qt.AlignVCenter
                                                    source: Theme.getBtDeviceIcon(device)
                                                    sourceSize: Qt.size(18, 18)
                                                    layer.enabled: true
                                                    layer.effect: MultiEffect {
                                                        colorization: 1.0
                                                        colorizationColor: device.connected ? root.activeBtColor : root.contentTextColor
                                                    }
                                                }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    Layout.alignment: Qt.AlignVCenter
                                                    spacing: 1

                                                    // Nombre con Marquee cuando desborda
                                                    MenuMarqueeText {
                                                        Layout.fillWidth: true
                                                        text: device.name
                                                        color: device.connected ? root.activeBtColor : root.contentTextColor
                                                        pixelSize: Theme.fontSizeBody
                                                        bold: device.connected
                                                        gap: 36
                                                        active: root.visible
                                                        pauseDuration: 1500
                                                        msPerPx: 14
                                                        minDuration: 2000
                                                        elideWhenInactive: false
                                                    }

                                                    // Subtítulo Estado/Batería con Marquesina
                                                    MenuMarqueeText {
                                                        visible: device.connected || device.state === BluetoothDeviceState.Connecting
                                                        Layout.fillWidth: true
                                                        text: {
                                                            if (device.state === BluetoothDeviceState.Connecting)
                                                                return I18n.t("common.actions.connecting", "Conectando…")
                                                            var batt = device.battery
                                                            var hasBatt = (device.batteryAvailable && batt > 0) || (batt !== undefined && batt > 0)
                                                            if (hasBatt) {
                                                                var pct = (batt <= 1.0 && batt > 0) ? Math.round(batt * 100) : Math.round(batt)
                                                                return I18n.t("common.states.connected", "Conectado") + " · " + pct + "%"
                                                            }
                                                            return I18n.t("common.states.connected", "Conectado")
                                                        }
                                                        color: device.connected
                                                            ? Qt.rgba(root.activeBtColor.r, root.activeBtColor.g, root.activeBtColor.b, 0.85)
                                                            : Qt.rgba(root.contentTextColor.r, root.contentTextColor.g, root.contentTextColor.b, 0.78)
                                                        pixelSize: Theme.fontSizeSmall
                                                        gap: 36
                                                        active: root.visible
                                                        pauseDuration: 1500
                                                        msPerPx: 14
                                                        minDuration: 2000
                                                        elideWhenInactive: false
                                                    }
                                                }
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: !device.connected && device.state !== BluetoothDeviceState.Connecting ? Qt.PointingHandCursor : Qt.ArrowCursor
                                                onClicked: {
                                                    if (!device.connected && device.state !== BluetoothDeviceState.Connecting) {
                                                        if (typeof device.connect === "function") {
                                                            device.connect()
                                                        } else {
                                                            BluetoothState.connectDevice(device.address)
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        // Botón Desconectar (badge al estar conectado)
                                        Rectangle {
                                            id: disconnBtn
                                            visible: device.connected
                                            width: 32; height: 32; radius: 10
                                            clip: true
                                            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                            color: disHov.containsMouse
                                                ? Qt.rgba(1, 0, 0, 0.25)
                                                : "transparent"

                                            Behavior on color {
                                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                                ColorAnimation { duration: 100 }
                                            }

                                            Image {
                                                anchors.centerIn: parent
                                                width: 16; height: 16
                                                source: Theme.iconsPath + "close.svg"
                                                sourceSize: Qt.size(16, 16)
                                                layer.enabled: true
                                                layer.effect: MultiEffect {
                                                    colorization: 1.0
                                                    colorizationColor: disHov.containsMouse ? Theme.danger : (device.connected ? root.activeBtColor : root.contentTextColor)
                                                }
                                            }

                                            HoverHandler { id: disHov }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    console.log("[BT] Disconnecting device:", device.name)
                                                    if (typeof device.disconnect === "function") {
                                                        device.disconnect()
                                                    } else {
                                                        BluetoothState.disconnectDevice(device.address)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // BOTÓN INFERIOR: [Gestionar Bluetooth]
        SubmenuManageFooter {
            text: I18n.t("applets.bluetooth.manage", "Gestionar Bluetooth")
            configSection: "bluetooth"
            baseColor: root.btEnabled ? root.contentTextColor : Theme.accent
            contentColor: root.btEnabled ? root.activeBtColor : Theme.textOn(Theme.accent)
            fontPixelSize: Theme.fontSizeBody
            solidContrastMode: true
            activeContrast: root.btEnabled
        }
    }
}
