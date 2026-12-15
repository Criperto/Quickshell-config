// StatusCluster.qml — Cluster unificado de estado (Notificaciones, Volumen, Bluetooth, Red)

import QtQuick
import QtQuick.Effects
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import CripertoShell 1.0

Item {
    id: statusCluster

    property var widgetConfig: ({})
    property bool isVertical: false

    readonly property bool showNotif: !widgetConfig || widgetConfig.showNotif !== false
    readonly property bool showVolume: !widgetConfig || widgetConfig.showVolume !== false
    readonly property bool showBluetooth: !widgetConfig || widgetConfig.showBluetooth !== false
    readonly property bool showNetwork: !widgetConfig || widgetConfig.showNetwork !== false

    height: isVertical ? statusClusterRow.implicitHeight : BarStyleConfig.barHeight
    width: isVertical ? BarStyleConfig.barHeight : statusClusterRow.implicitWidth
    anchors.verticalCenter: !isVertical && parent ? parent.verticalCenter : undefined
    anchors.horizontalCenter: isVertical && parent ? parent.horizontalCenter : undefined

    readonly property var _btAdapter: Bluetooth.defaultAdapter
    readonly property bool _btAvailable: BluetoothState.available || (Bluetooth.defaultAdapter != null)
    readonly property bool _btEnabled: BluetoothState.enabled || (_btAdapter ? _btAdapter.enabled : false)

    function networkIconSource(): string {
        if (WifiState.ethernetConnected)    return Theme.iconsPath + "ethernet.svg"
        if (!WifiState.isConnected)         return Theme.iconsPath + "wifi-off.svg"
        if (WifiState.signalLevel === 1)    return Theme.iconsPath + "wifi-1.svg"
        if (WifiState.signalLevel === 2)    return Theme.iconsPath + "wifi-2.svg"
        return Theme.iconsPath + "wifi-3.svg"
    }

    function bluetoothIconSource(): string {
        if (!_btAvailable || !_btEnabled)
            return Theme.iconsPath + "bluetooth-off.svg"
        if (BluetoothState.hasConnectedDevice)
            return Theme.iconsPath + "bluetooth-connected.svg"
        var devs = _btAdapter ? _btAdapter.devices : null
        if (devs && devs.values) {
            var arr = devs.values
            for (var i = 0; i < arr.length; i++) {
                if (arr[i] && arr[i].connected)
                    return Theme.iconsPath + "bluetooth-connected.svg"
            }
        }
        return Theme.iconsPath + "bluetooth.svg"
    }

    function volumeIconSource(): string {
        var sink = Pipewire.defaultAudioSink
        if (!sink || !sink.audio) return Theme.iconsPath + "audio-volume-high.svg"
        if (sink.audio.muted || sink.audio.volume <= 0.0) return Theme.iconsPath + "audio-volume-muted.svg"
        var v = sink.audio.volume
        if (v <= 0.33) return Theme.iconsPath + "audio-volume-low.svg"
        if (v <= 0.66) return Theme.iconsPath + "audio-volume-medium.svg"
        return Theme.iconsPath + "audio-volume-high.svg"
    }

    Grid {
        id: statusClusterRow
        anchors.centerIn: parent
        columns: statusCluster.isVertical ? 1 : 4
        rows: statusCluster.isVertical ? 4 : 1
        spacing: 3

        // Ícono notificaciones
        Rectangle {
            id: notifBtn
            visible: statusCluster.showNotif
            width: statusCluster.isVertical ? BarStyleConfig.barHeight : Math.round(BarStyleConfig.barHeight * (20.0 / 30.0))
            height: statusCluster.isVertical ? Math.round(BarStyleConfig.barHeight * (20.0 / 30.0)) : BarStyleConfig.barHeight
            color: "transparent"

            property color iconColor: {
                if (NotificationStore.doNotDisturb) return Theme.muted
                if (NotificationStore.unreadCount > 0) return Theme.accent
                return Theme.text
            }
            Behavior on iconColor {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: Theme.animFast }
            }

            Image {
                id: notifIcon
                width: Math.max(10, Math.round(BarStyleConfig.barHeight * (15.0 / 30.0)))
                height: width
                anchors.centerIn: parent
                source: NotificationStore.doNotDisturb
                    ? Theme.iconsPath + "notifications-off.svg"
                    : (NotificationStore.unreadCount > 0
                        ? Theme.iconsPath + "notifications-unread.svg"
                        : Theme.iconsPath + "notifications.svg")
                sourceSize: Qt.size(width, height)

                layer.enabled: visible
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: notifBtn.iconColor
                }

                property real _prevUnread: 0
                Connections {
                    target: NotificationStore
                    function onUnreadCountChanged() {
                        if (NotificationStore.unreadCount > notifIcon._prevUnread
                            && !NotificationStore.doNotDisturb
                            && Theme.animationsEnabled
                            && !GamemodeService.gamemodeActive) {
                            notifPop.restart()
                        }
                        notifIcon._prevUnread = NotificationStore.unreadCount
                    }
                }
                SequentialAnimation {
                    id: notifPop
                    NumberAnimation { target: notifIcon; property: "scale"; to: 1.35; duration: 100; easing.type: Easing.OutQuad }
                    NumberAnimation { target: notifIcon; property: "scale"; to: 1.0;  duration: 160; easing.type: Easing.InOutQuad }
                }
            }
        }

        // Ícono volumen
        Rectangle {
            id: volumeBtn
            visible: statusCluster.showVolume
            width: statusCluster.isVertical ? BarStyleConfig.barHeight : Math.round(BarStyleConfig.barHeight * (20.0 / 30.0))
            height: statusCluster.isVertical ? Math.round(BarStyleConfig.barHeight * (20.0 / 30.0)) : BarStyleConfig.barHeight
            color: "transparent"

            PwObjectTracker { objects: [ Pipewire.defaultAudioSink ] }

            Image {
                width: Math.max(10, Math.round(BarStyleConfig.barHeight * (15.0 / 30.0)))
                height: width
                anchors.centerIn: parent
                source: statusCluster.volumeIconSource()
                sourceSize: Qt.size(width, height)
                layer.enabled: visible
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: Theme.text
                }
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.NoButton
                onWheel: (wheel) => {
                    var sink = Pipewire.defaultAudioSink
                    if (sink && sink.audio && wheel.angleDelta.y !== 0) {
                        var delta = wheel.angleDelta.y / 120
                        sink.audio.volume = AudioConfig.clampVolume(sink.audio.volume + delta * (AudioConfig.scrollStep / 100.0))
                        OsdManager.show("volume")
                    } else {
                        wheel.accepted = false
                    }
                }
            }
        }

        // Ícono bluetooth
        Rectangle {
            id: bluetoothBtn
            visible: statusCluster.showBluetooth && statusCluster._btAvailable
            width: statusCluster.isVertical ? BarStyleConfig.barHeight : Math.round(BarStyleConfig.barHeight * (20.0 / 30.0))
            height: statusCluster.isVertical ? Math.round(BarStyleConfig.barHeight * (20.0 / 30.0)) : BarStyleConfig.barHeight
            color: "transparent"

            Image {
                visible: bluetoothBtn.visible
                width: Math.max(10, Math.round(BarStyleConfig.barHeight * (15.0 / 30.0)))
                height: width
                anchors.centerIn: parent
                source: statusCluster.bluetoothIconSource()
                sourceSize: Qt.size(width, height)
                opacity: statusCluster._btEnabled ? 1.0 : 0.45
                layer.enabled: visible
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: Theme.text
                }
            }
        }

        // Ícono de red
        Rectangle {
            id: networkBtn
            visible: statusCluster.showNetwork && (WifiState.wifiAvailable || WifiState.ethernetConnected)
            width: statusCluster.isVertical ? BarStyleConfig.barHeight : Math.round(BarStyleConfig.barHeight * (20.0 / 30.0))
            height: statusCluster.isVertical ? Math.round(BarStyleConfig.barHeight * (20.0 / 30.0)) : BarStyleConfig.barHeight
            color: "transparent"

            Image {
                visible: networkBtn.visible
                width: Math.max(10, Math.round(BarStyleConfig.barHeight * (15.0 / 30.0)))
                height: width
                anchors.centerIn: parent
                source: statusCluster.networkIconSource()
                sourceSize: Qt.size(width, height)
                layer.enabled: visible
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: Theme.text
                }
            }
        }
    }

    MouseArea {
        z: -1
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: SidePanelConfig.toggle()
    }
}
