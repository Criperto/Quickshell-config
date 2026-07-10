import Quickshell
import Quickshell.Widgets
import Quickshell.Wayland
import Quickshell.Bluetooth
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import ".."

Scope {
    id: root

    readonly property BluetoothAdapter adapter: Bluetooth.defaultAdapter
    readonly property bool btAvailable: Bluetooth.defaultAdapter != null
    readonly property bool btEnabled: adapter?.enabled ?? false

    Component.onCompleted: console.log("[BT] Applet: adapter=", root.adapter, "avail=", root.btAvailable, "enabled=", root.btEnabled)
    onAdapterChanged: console.log("[BT] Applet: defaultAdapter changed:", Bluetooth.defaultAdapter)

    property string connectError: ""

    Timer {
        id: errorTimer
        interval: 5000
        repeat: false
        onTriggered: root.connectError = ""
    }

    Process {
        id: openConfigAppProc
        command: ["/usr/bin/qs", "ipc", "call", "configApp", "select", "bluetooth"]
        running: false
    }

    Timer {
        id: btMgrCloseTimer
        interval: 100
        repeat: false
        onTriggered: AppletManager.close()
    }

    AppletPopup {
        id: popup
        appletName: "bluetooth"

        contentComponent: Component {
            Item {
                id: btCardContainer
                width: btCard.width
                height: btCard.height

                property bool loading:     false
                property bool firstLoad:   false
                property bool isReady:     false

                Timer {
                    id: readyTimer
                    interval: 50
                    onTriggered: {
                        btCardContainer.isReady = true
                    }
                }

                Component.onCompleted: readyTimer.start()

                // ── Tarjeta ───────────────────────────────────────────────────
                Rectangle {
                    id: btCard


                opacity: (AppletManager.prevCardWidth === 0 && !btCardContainer.isReady) ? 0.0 : 1.0
                Behavior on opacity {
                    enabled: !GamemodeService.gamemodeActive
                     NumberAnimation { duration: 150 } }

                width:  320
                height: contentCol.implicitHeight + 24
                Behavior on height { enabled: !GamemodeService.gamemodeActive && (btCardContainer.isReady); NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }


                radius: 16
                color:  "transparent"

                Component.onCompleted: {
                    AppletManager.cardWidth  = width
                    AppletManager.cardHeight = height
                }
                onWidthChanged:  AppletManager.cardWidth  = width
                onHeightChanged: AppletManager.cardHeight = height

                MouseArea { anchors.fill: parent; onClicked: {} }

                ColumnLayout {
                    id: contentCol
                    anchors {
                        top:         parent.top
                        left:        parent.left
                        right:       parent.right
                        topMargin:   12
                        leftMargin:  12
                        rightMargin: 12
                    }
                    spacing: 8

                    // ── Encabezado ────────────────────────────────────────────
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Image {
                            width:  18; height: 18
                            Layout.alignment: Qt.AlignVCenter
                            source: Theme.iconsPath + (root.btEnabled ? "bluetooth.svg" : "bluetooth-off.svg")
                            sourceSize: Qt.size(18, 18)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization:      1.0
                                colorizationColor: root.btEnabled ? Theme.color1 : Theme.muted
                            }
                        }

                        Text {
                            text:  I18n.t("applets.bluetooth.title")
                            color: Theme.text
                            font { family: Theme.fontFamily; pixelSize: 14; bold: true }
                        }

                        Text {
                            text: !root.btAvailable ? I18n.t("applets.bluetooth.state_unavailable")
                                : root.btEnabled    ? I18n.t("applets.bluetooth.state_on")
                                :                     I18n.t("applets.bluetooth.state_off")
                            color: root.btEnabled && root.btAvailable
                                        ? Theme.success : Theme.muted
                            font { family: Theme.fontFamily; pixelSize: 11 }
                            Layout.fillWidth: true
                            elide:            Text.ElideRight
                        }

                        // Switch
                        Rectangle {
                            visible: root.btAvailable
                            width:   34; height: 18; radius: 9
                            color: root.btEnabled
                                ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.85)
                                : Qt.hsva(Theme.muted.hsvHue,   Theme.muted.hsvSaturation,   Theme.muted.hsvValue,   0.4)
                            Behavior on color {
                                enabled: !GamemodeService.gamemodeActive
                                 ColorAnimation { duration: 200 } }

                            Rectangle {
                                width: 12; height: 12; radius: 6
                                color: Theme.text
                                anchors.verticalCenter: parent.verticalCenter
                                x: root.btEnabled ? parent.width - width - 3 : 3
                                Behavior on x {
                                    enabled: !GamemodeService.gamemodeActive
                                     NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape:  Qt.PointingHandCursor
                                onClicked: {
                                    if (root.adapter)
                                        root.adapter.enabled = !root.adapter.enabled
                                }
                            }
                        }
                    }

                    // ── Separador ─────────────────────────────────────────────
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight:   1
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                    }

                    // ── BT apagado / no disponible ────────────────────────────
                    Text {
                        visible: !root.btEnabled || !root.btAvailable
                        text: !root.btAvailable
                                ? I18n.t("applets.bluetooth.no_adapter")
                                : I18n.t("applets.bluetooth.turn_on_hint")
                        color:               Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 11 }
                        Layout.fillWidth:    true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode:            Text.WordWrap
                        topPadding:          8
                        bottomPadding:       8
                    }

                    // ── Lista de dispositivos ─────────────────────────────────
                    ColumnLayout {
                        visible:          root.btEnabled && root.btAvailable
                        Layout.fillWidth: true
                        spacing:          0

                        Text {
                            Layout.fillWidth: true
                            text:  I18n.t("applets.bluetooth.devices_saved")
                            color: Theme.muted
                            font { family: Theme.fontFamily; pixelSize: 10; capitalization: Font.AllUppercase; letterSpacing: 0.8 }
                        }

                        Repeater {
                            id: deviceRepeater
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
                                        width: parent ? parent.width : 280
                                        height: 48
                                        radius: 6
                                        clip: true

                                        readonly property bool _isConnecting: device.state === BluetoothDeviceState.Connecting

                                        color: {
                                            if (device.connected)
                                                return rowMa.containsMouse
                                                    ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Math.min(1.0, Theme.success.hsvValue + 0.10), 0.25)
                                                    : Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.15)
                                            if (_isConnecting)
                                                return Qt.hsva(Theme.color1.hsvHue, Theme.color1.hsvSaturation, Theme.color1.hsvValue, 0.12)
                                            if (rowMa.containsMouse)
                                                return Qt.hsva(Theme.color1.hsvHue, Theme.color1.hsvSaturation, Theme.color1.hsvValue, 0.18)
                                            return "transparent"
                                        }
                                        Behavior on color {
                                            enabled: !GamemodeService.gamemodeActive
                                             ColorAnimation { duration: 120 } }

                                        RowLayout {
                                            anchors { fill: parent; leftMargin: 8; rightMargin: 8; topMargin: 6; bottomMargin: 6 }
                                            spacing: 10

                                            Image {
                                                width: 18; height: 18
                                                Layout.alignment: Qt.AlignVCenter
                                                source:     Quickshell.iconPath(device.icon)
                                                sourceSize: Qt.size(18, 18)
                                                layer.enabled: true
                                                layer.effect: MultiEffect {
                                                    colorization:      1.0
                                                    colorizationColor: device.connected ? Theme.success : Theme.color1
                                                }
                                            }

                                            Column {
                                                Layout.fillWidth: true
                                                spacing: 2

                                                Text {
                                                    width: parent.width
                                                    text:  device.name
                                                    color: Theme.text
                                                    font { family: Theme.fontFamily; pixelSize: 12; bold: device.connected }
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    visible: device.connected || _isConnecting
                                                    text: {
                                                        if (_isConnecting)
                                                            return I18n.t("common.actions.connecting")
                                                        if (device.batteryAvailable)
                                                            return I18n.t("common.states.connected") + " · " + Math.round(device.battery * 100) + "%"
                                                        return I18n.t("common.states.connected")
                                                    }
                                                    color: _isConnecting ? Theme.warning : Theme.text
                                                    opacity: _isConnecting ? 1.0 : 0.8
                                                    font { family: Theme.fontFamily; pixelSize: 10 }
                                                }
                                            }

                                            Rectangle {
                                                id: disconnectBtn
                                                visible: device.connected
                                                width: 36; height: 36; radius: 18
                                                Layout.alignment: Qt.AlignVCenter
                                                color: disconnBtnHov.containsMouse
                                                    ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.25)
                                                    : "transparent"
                                                Behavior on color {
                                                    enabled: !GamemodeService.gamemodeActive
                                                     ColorAnimation { duration: 100 } }

                                                Image {
                                                    anchors.centerIn: parent
                                                    source:     Theme.iconsPath + "close.svg"
                                                    width:  24; height: 24
                                                    sourceSize: Qt.size(18, 18)
                                                    layer.enabled: true
                                                    layer.effect: MultiEffect {
                                                        colorization:      1.0
                                                        colorizationColor: disconnBtnHov.containsMouse ? Theme.warning : Theme.muted
                                                    }
                                                }

                                                HoverHandler { id: disconnBtnHov }
                                                MouseArea {
                                                    anchors.fill:    parent
                                                    acceptedButtons: Qt.NoButton
                                                    cursorShape:     Qt.PointingHandCursor
                                                }
                                                TapHandler {
                                                    onTapped: device.disconnect()
                                                }
                                            }
                                        }

                                        MouseArea {
                                            id:              rowMa
                                            anchors.fill:    parent
                                            hoverEnabled:    true
                                            acceptedButtons: Qt.NoButton
                                            cursorShape:     !device.connected && device.state !== BluetoothDeviceState.Connecting
                                                                ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        }

                                        TapHandler {
                                            onTapped: {
                                                if (device.connected || device.state === BluetoothDeviceState.Connecting) return
                                                device.connect()
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Text {
                            visible:             !btCardContainer.loading && deviceRepeater.count === 0
                            Layout.fillWidth:    true
                            text:                I18n.t("applets.bluetooth.no_saved_devices")
                            color:               Theme.muted
                            font { family: Theme.fontFamily; pixelSize: 11 }
                            horizontalAlignment: Text.AlignHCenter
                            topPadding:          8
                            bottomPadding:       8
                        }
                    }

                    // ── Error de conexión ─────────────────────────────────────
                    RowLayout {
                        visible:          root.connectError !== ""
                        Layout.fillWidth: true
                        spacing:          6

                        Image {
                            width: 12; height: 12
                            source:     Theme.iconsPath + "alert.svg"
                            sourceSize: Qt.size(12, 12)
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.warning }
                        }
                        Text {
                            text:             root.connectError
                            color:            Theme.warning
                            font { family: Theme.fontFamily; pixelSize: 11 }
                            Layout.fillWidth: true
                            wrapMode:         Text.WordWrap
                        }
                    }

                    // ── Separador ─────────────────────────────────────────────
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight:   1
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                    }

                    // ── Botón: abrir gestor en ConfigApp ──────────────────────
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight:   32
                        radius:           7
                        color: btMgrMa.containsMouse
                            ? Qt.hsva(Theme.color1.hsvHue, Theme.color1.hsvSaturation,
                                      Math.min(1.0, Theme.color1.hsvValue + 0.05), 0.32)
                            : Qt.hsva(Theme.color1.hsvHue, Theme.color1.hsvSaturation,
                                      Theme.color1.hsvValue, 0.14)
                        Behavior on color {
                            enabled: !GamemodeService.gamemodeActive
                             ColorAnimation { duration: 120 } }

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 6

                            Image {
                                width: 13; height: 13
                                sourceSize: Qt.size(13, 13)
                                source: Theme.iconsPath + "bluetooth.svg"
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: Theme.color1
                                }
                            }

                            Text {
                                text:  I18n.t("applets.bluetooth.manage")
                                color: Theme.color1
                                font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                            }
                        }

                        MouseArea {
                            id:           btMgrMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape:  Qt.PointingHandCursor
                            onClicked: {
                                openConfigAppProc.running = true
                                btMgrCloseTimer.start()
                            }
                        }
                    }

                    Item { implicitHeight: 2 }
                }
            }

            }
        }
    }
}

