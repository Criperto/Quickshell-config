// ─────────────────────────────────────────────────────────────────────────────
// BluetoothSubmenu.qml — Vista detallada del menú Bluetooth (SidePanel)
// ─────────────────────────────────────────────────────────────────────────────

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import quickshell 1.0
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

        // ── ENCABEZADO: [chevron-left.svg] [Ícono + Título] [Switch Toggle] ──
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                width: 32; height: 32; radius: 8
                clip: true
                color: Qt.rgba(1, 1, 1, 0.12)

                Image {
                    anchors.centerIn: parent
                    width: 18; height: 18
                    source: Theme.iconsPath + "chevron-left.svg"
                    sourceSize: Qt.size(18, 18)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: root.contentTextColor
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (panelRoot) panelRoot.closeBtMenu()
                }
            }

            Image {
                width: 20; height: 20
                Layout.alignment: Qt.AlignVCenter
                source: Theme.iconsPath + (root.btEnabled ? "bluetooth.svg" : "bluetooth-off.svg")
                sourceSize: Qt.size(20, 20)
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: root.contentTextColor
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 1

                Text {
                    text: I18n.t("applets.bluetooth.title", "Bluetooth")
                    color: root.contentTextColor
                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeTitle; bold: true }
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }

                Text {
                    id: headerSubLabel
                    text: {
                        if (!root.btAvailable) return I18n.t("applets.bluetooth.state_unavailable", "No disponible")
                        var raw = root.btEnabled ? I18n.t("applets.bluetooth.state_on", "Activado") : I18n.t("applets.bluetooth.state_off", "Desactivado")
                        return raw.replace(/^[·\s-]+/, "")
                    }
                    color: Qt.hsva(root.contentTextColor.hsvHue, root.contentTextColor.hsvSaturation, root.contentTextColor.hsvValue, 0.7)
                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall }
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
            }

            // Switch ON/OFF
            Rectangle {
                width: 38; height: 22; radius: 11
                color: root.btEnabled ? Qt.rgba(1, 1, 1, 0.35) : Qt.rgba(0, 0, 0, 0.4)

                Rectangle {
                    width: 16; height: 16; radius: 8
                    color: root.contentTextColor
                    anchors.verticalCenter: parent.verticalCenter
                    x: root.btEnabled ? parent.width - width - 3 : 3
                    Behavior on x {
                        enabled: Theme.animationsEnabled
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

        // ── CONTENIDO PRINCIPAL: LISTA DE DISPOSITIVOS BT ────────────────────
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
                color: Qt.hsva(root.contentTextColor.hsvHue, root.contentTextColor.hsvSaturation, root.contentTextColor.hsvValue, 0.6)
                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSubheading }
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
            }

            ScrollView {
                anchors.fill: parent
                visible: root.btEnabled && root.btAvailable
                clip: true

                ScrollBar.vertical: ScrollBar {
                    id: sidePanelBtSb
                    policy: GeneralConfig.hideScrollbars ? ScrollBar.AlwaysOff : ScrollBar.AsNeeded
                    visible: !GeneralConfig.hideScrollbars && (size < 1.0)
                    width: 4
                    anchors.right: parent.right
                    anchors.rightMargin: 0
                    contentItem: Rectangle {
                        implicitWidth: 4
                        radius: 2
                        color: Qt.hsva(root.contentTextColor.hsvHue, root.contentTextColor.hsvSaturation, root.contentTextColor.hsvValue, 0.4)
                    }
                }

                ColumnLayout {
                    width: parent.width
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
                                        : (itemHov.hovered ? Qt.rgba(1, 1, 1, 0.14) : "transparent")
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
                                                    Item {
                                                        id: nameClip
                                                        Layout.fillWidth: true
                                                        height: nameTextA.implicitHeight
                                                        clip: true

                                                        readonly property bool overflows: nameTextA.implicitWidth > nameClip.width
                                                        readonly property real gap: 36
                                                        readonly property real stride: nameTextA.implicitWidth + gap
                                                        property real offset: 0

                                                        SequentialAnimation on offset {
                                                            running: nameClip.overflows && Theme.animationsEnabled && root.visible
                                                            loops: Animation.Infinite
                                                            PauseAnimation { duration: 1500 }
                                                            NumberAnimation {
                                                                from: 0; to: -nameClip.stride
                                                                duration: Math.max(2000, nameClip.stride * 14)
                                                                easing.type: Easing.Linear
                                                            }
                                                        }

                                                        Text {
                                                            id: nameTextA
                                                            x: nameClip.overflows ? nameClip.offset : 0
                                                            text: device.name
                                                            color: device.connected ? root.activeBtColor : root.contentTextColor
                                                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody; bold: device.connected }
                                                            onTextChanged: nameClip.offset = 0
                                                        }

                                                        Text {
                                                            x: nameClip.overflows ? nameClip.offset + nameClip.stride : 0
                                                            visible: nameClip.overflows
                                                            text: nameTextA.text
                                                            color: nameTextA.color
                                                            font: nameTextA.font
                                                        }
                                                    }

                                                    // Subtítulo Estado/Batería con Marquesina
                                                    Item {
                                                        id: subClip
                                                        visible: device.connected || device.state === BluetoothDeviceState.Connecting
                                                        Layout.fillWidth: true
                                                        height: subTextA.implicitHeight
                                                        clip: true

                                                        readonly property bool overflows: subTextA.implicitWidth > subClip.width
                                                        readonly property real gap: 36
                                                        readonly property real stride: subTextA.implicitWidth + gap
                                                        property real offset: 0

                                                        SequentialAnimation on offset {
                                                            running: subClip.overflows && Theme.animationsEnabled && root.visible
                                                            loops: Animation.Infinite
                                                            PauseAnimation { duration: 1500 }
                                                            NumberAnimation {
                                                                from: 0; to: -subClip.stride
                                                                duration: Math.max(2000, subClip.stride * 14)
                                                                easing.type: Easing.Linear
                                                            }
                                                        }

                                                        Text {
                                                            id: subTextA
                                                            x: subClip.overflows ? subClip.offset : 0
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
                                                                ? Qt.hsva(root.activeBtColor.hsvHue, root.activeBtColor.hsvSaturation, root.activeBtColor.hsvValue, 0.8)
                                                                : Qt.hsva(root.contentTextColor.hsvHue, root.contentTextColor.hsvSaturation, root.contentTextColor.hsvValue, 0.7)
                                                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall }
                                                            onTextChanged: subClip.offset = 0
                                                        }

                                                        Text {
                                                            x: subClip.overflows ? subClip.offset + subClip.stride : 0
                                                            visible: subClip.overflows
                                                            text: subTextA.text
                                                            color: subTextA.color
                                                            font: subTextA.font
                                                        }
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
                                                enabled: Theme.animationsEnabled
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

        // ── BOTÓN INFERIOR: [Gestionar Bluetooth] ────────────────────────────
        Rectangle {
            id: gestionBtn
            Layout.fillWidth: true
            height: 42
            radius: 12
            clip: true

            readonly property color btnBaseBg: root.btEnabled ? root.contentTextColor : Theme.accent
            readonly property color btnContentColor: root.btEnabled ? root.activeBtColor : Theme.textOn(Theme.accent)

            color: root.btEnabled
                ? (gestionMa.pressed
                    ? Qt.hsva(btnBaseBg.hsvHue, btnBaseBg.hsvSaturation, Math.max(0, btnBaseBg.hsvValue - 0.1), 0.95)
                    : (gestionHov.containsMouse
                        ? Qt.hsva(btnBaseBg.hsvHue, btnBaseBg.hsvSaturation, Math.min(1, btnBaseBg.hsvValue + 0.08), 0.9)
                        : btnBaseBg))
                : (gestionMa.pressed
                    ? Qt.hsva(btnBaseBg.hsvHue, btnBaseBg.hsvSaturation, Math.max(0, btnBaseBg.hsvValue - 0.12), 0.9)
                    : (gestionHov.containsMouse
                        ? Qt.hsva(btnBaseBg.hsvHue, btnBaseBg.hsvSaturation, Math.min(1, btnBaseBg.hsvValue + 0.08), 0.95)
                        : btnBaseBg))

            Behavior on color {
                enabled: Theme.animationsEnabled
                ColorAnimation { duration: 120 }
            }

            RowLayout {
                anchors.centerIn: parent
                spacing: 6

                Image {
                    width: 14; height: 14
                    source: Theme.iconsPath + "settings.svg"
                    sourceSize: Qt.size(14, 14)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: gestionBtn.btnContentColor
                    }
                }

                Text {
                    text: I18n.t("applets.bluetooth.manage", "Gestionar Bluetooth")
                    color: gestionBtn.btnContentColor
                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody; bold: true }
                }
            }

            HoverHandler { id: gestionHov }
            MouseArea {
                id: gestionMa
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: Quickshell.execDetached(["qs", "ipc", "call", "configApp", "select", "bluetooth"])
            }
        }
    }
}
