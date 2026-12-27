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
    property var mainBarRef: null

    readonly property int _effBarHeight: (mainBarRef && mainBarRef._effHeight > 0) ? mainBarRef._effHeight : BarStyleConfig.barHeight
    readonly property int _slotSide: Math.round(statusCluster._effBarHeight * (20.0 / 30.0))
    readonly property int _iconSide: Math.max(10, Math.round(statusCluster._effBarHeight * (15.0 / 30.0)))

    readonly property bool showNotif: !widgetConfig || widgetConfig.showNotif !== false
    readonly property bool showVolume: !widgetConfig || widgetConfig.showVolume !== false
    readonly property bool showBluetooth: !widgetConfig || widgetConfig.showBluetooth !== false
    readonly property bool showNetwork: !widgetConfig || widgetConfig.showNetwork !== false

    height: isVertical ? statusClusterRow.implicitHeight : statusCluster._effBarHeight
    width: isVertical ? statusCluster._effBarHeight : statusClusterRow.implicitWidth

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

    readonly property var _defaultOrder: ["notif", "volume", "bluetooth", "network"]
    readonly property var orderedItems: {
        var raw = (widgetConfig && Array.isArray(widgetConfig.itemOrder)) ? widgetConfig.itemOrder : []
        var seen = ({})
        var out = []
        for (var i = 0; i < raw.length; i++) {
            var k = String(raw[i] || "")
            if (_defaultOrder.indexOf(k) !== -1 && !seen[k]) {
                seen[k] = true
                out.push(k)
            }
        }
        for (var j = 0; j < _defaultOrder.length; j++) {
            var defKey = _defaultOrder[j]
            if (!seen[defKey]) out.push(defKey)
        }
        return out
    }

    function isItemVisible(key) {
        if (key === "notif") return statusCluster.showNotif
        if (key === "volume") return statusCluster.showVolume
        if (key === "bluetooth") return statusCluster.showBluetooth && statusCluster._btAvailable
        if (key === "network") return statusCluster.showNetwork && (WifiState.wifiAvailable || WifiState.ethernetConnected)
        return false
    }

    function componentForKey(key) {
        if (key === "notif") return notifComp
        if (key === "volume") return volumeComp
        if (key === "bluetooth") return bluetoothComp
        if (key === "network") return networkComp
        return null
    }

    Grid {
        id: statusClusterRow
        anchors.centerIn: parent
        columns: statusCluster.isVertical ? 1 : statusCluster.orderedItems.length
        rows: statusCluster.isVertical ? statusCluster.orderedItems.length : 1
        spacing: 3

        Repeater {
            model: statusCluster.orderedItems

            delegate: Loader {
                required property string modelData
                readonly property bool _itemVis: statusCluster.isItemVisible(modelData)
                visible: _itemVis
                active: _itemVis
                sourceComponent: statusCluster.componentForKey(modelData)
            }
        }
    }

    // Ícono notificaciones
    Component {
        id: notifComp
        Rectangle {
            id: notifBtn
            width: statusCluster.isVertical ? statusCluster._effBarHeight : statusCluster._slotSide
            height: statusCluster.isVertical ? statusCluster._slotSide : statusCluster._effBarHeight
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
                width: statusCluster._iconSide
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
    }

    // Ícono volumen
    Component {
        id: volumeComp
        Rectangle {
            id: volumeBtn
            width: statusCluster.isVertical ? statusCluster._effBarHeight : statusCluster._slotSide
            height: statusCluster.isVertical ? statusCluster._slotSide : statusCluster._effBarHeight
            color: "transparent"

            PwObjectTracker { objects: [ Pipewire.defaultAudioSink ] }

            Image {
                width: statusCluster._iconSide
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
    }

    // Ícono bluetooth
    Component {
        id: bluetoothComp
        Rectangle {
            id: bluetoothBtn
            width: statusCluster.isVertical ? statusCluster._effBarHeight : statusCluster._slotSide
            height: statusCluster.isVertical ? statusCluster._slotSide : statusCluster._effBarHeight
            color: "transparent"

            Image {
                visible: bluetoothBtn.visible
                width: statusCluster._iconSide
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
    }

    // Ícono de red
    Component {
        id: networkComp
        Rectangle {
            id: networkBtn
            width: statusCluster.isVertical ? statusCluster._effBarHeight : statusCluster._slotSide
            height: statusCluster.isVertical ? statusCluster._slotSide : statusCluster._effBarHeight
            color: "transparent"

            Image {
                visible: networkBtn.visible
                width: statusCluster._iconSide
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
