import Quickshell
import Quickshell.Widgets
import Quickshell.Wayland
import Quickshell.Networking
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import ".."

Scope {
    id: root

    property bool wifiEnabled:   WifiState.wifiEnabled
    property bool wifiAvailable: WifiState.wifiAvailable

    Process {
        id: directConnectProc
        command: ["/bin/sh", "-c", "echo"]
        running: false
        onRunningChanged: {
            if (!running) Qt.callLater(() => { root.refreshList() })
        }
    }

    Process {
        id: openConfigWifiProc
        command: ["/usr/bin/qs", "ipc", "call", "configApp", "select", "wifi"]
        running: false
    }

    Timer {
        id: wifiMgrCloseTimer
        interval: 100
        repeat: false
        onTriggered: AppletManager.close()
    }

    readonly property var wifiWindow: root

    // ── Estado local ──────────────────────────────────────────────────
    property bool   listing:          false
    property bool   firstLoad:        true
    property bool   isReady:          false
    property bool   rescanning:       false

    function refreshList() {
        savedProc.running = false
        savedProc.running = true
    }

    function tryConnectOrDelegate(ssid, security) {
        if (root.isOpen(security) || root.isSaved(ssid)) {
            directConnectProc.command = [
                "env",
                "WSSID=" + String(ssid),
                "/bin/sh", "-c",
                'if LC_ALL=C nmcli -t -f NAME connection show | grep -Fxq "$WSSID"; then ' +
                '  LC_ALL=C nmcli connection up "$WSSID" 2>&1; ' +
                'else LC_ALL=C nmcli dev wifi connect "$WSSID" 2>&1; fi'
            ]
            directConnectProc.running = true
        } else {
            openConfigWifiProc.command = ["/usr/bin/qs", "ipc", "call",
                "configApp", "selectWifi", ssid, "true"]
            openConfigWifiProc.running = true
            wifiMgrCloseTimer.start()
        }
    }

    Timer {
        id: readyTimer
        interval: 50
        onTriggered: {
            root.isReady = true
        }
    }

    Connections {
        target: root
        function onFirstLoadChanged() {
            if (!root.firstLoad) {
                readyTimer.start()
            }
        }
    }

    property bool   scanning:         listing || rescanning
    property var    listBuffer:       []
    property var    savedConnections: ({})

    ListModel { id: wifiModel }

    // ── Proceso: listar WiFi ─────────────────────────────────────────
    Process {
        id: listProc
        command: ["/bin/sh", "-c",
            "LC_ALL=C nmcli -t -e no -f IN-USE,SSID,SIGNAL,SECURITY dev wifi list --rescan no 2>/dev/null"]
        running: false
        stdout: SplitParser {
            onRead: line => {
                if (line.trim() !== "")
                    root.listBuffer.push(line)
            }
        }
        onRunningChanged: {
            if (running) {
                root.listBuffer = []
                wifiModel.clear()
                root.listing = true
            } else {
                root.parseList()
                root.listing = false
                if (root.firstLoad) root.firstLoad = false
            }
        }
    }

    // ── Proceso: rescan de hardware ───────────────────────────────────
    Process {
        id: rescanProc
        command: ["/bin/sh", "-c", "LC_ALL=C nmcli dev wifi rescan 2>/dev/null"]
        running: false
        onRunningChanged: {
            if (running)
                root.rescanning = true
            else
                rescanDelayTimer.restart()
        }
    }

    Timer {
        id: rescanDelayTimer
        interval: 2000
        repeat:   false
        onTriggered: {
            root.rescanning = false
            listProc.running = true
        }
    }

    // ── Proceso: perfiles guardados ─────────────────────────────────
    Process {
        id: savedProc
        command: ["/bin/sh", "-c", "LC_ALL=C nmcli -t -f NAME connection show 2>/dev/null"]
        running: false
        stdout: SplitParser {
            onRead: line => {
                var n = line.trim()
                if (n !== "") {
                    var o = root.savedConnections
                    o[n] = true
                    root.savedConnections = o
                }
            }
        }
        onRunningChanged: {
            if (!running) listProc.running = true
        }
    }

    Component.onCompleted: {
        savedProc.running = true
        rescanProc.running = true
    }

    // ── Funciones utilitarias ─────────────────────────────────────────

    function parseList() {
        var seen = {}
        for (var i = 0; i < listBuffer.length; i++) {
            var line  = listBuffer[i]
            var parts = line.split(":")
            if (parts.length < 4) continue
            var inUse    = (parts[0] === "*")
            var security = parts[parts.length - 1].trim()
            var signal   = parseInt(parts[parts.length - 2])
            var ssid     = parts.slice(1, parts.length - 2).join(":")
            if (ssid === "" || isNaN(signal)) continue
            if (seen[ssid]) continue
            seen[ssid] = true
            wifiModel.append({ ssid: ssid, signal: signal, security: security, inUse: inUse })
        }
    }

    function isOpen(security) {
        var s = security.toLowerCase()
        return s === "--" || s === "" || s === "none"
    }

    function isSaved(ssid) {
        return savedConnections[ssid] === true
    }

    function wifiHeaderIcon() {
        if (!WifiState.isConnected)      return Theme.iconsPath + "wifi-off.svg"
        if (WifiState.signalLevel === 1) return Theme.iconsPath + "wifi-1.svg"
        if (WifiState.signalLevel === 2) return Theme.iconsPath + "wifi-2.svg"
        return Theme.iconsPath + "wifi-3.svg"
    }



    AppletPopup {
        id: popup
        appletName: "wifi"

        contentComponent: Component {
            Item {
                id: wifiCardContainer
                width: wifiCard.width
                height: wifiCard.height

                ClippingRectangle {
                    id: wifiCard

                    opacity: (AppletManager.prevCardWidth === 0 && !root.isReady) ? 0.0 : 1.0
                    Behavior on opacity {
                        enabled: !GamemodeService.gamemodeActive
                         NumberAnimation { duration: 150 } }

                    width:  320
                    height: contentCol.implicitHeight + 24
                    Behavior on height { enabled: !GamemodeService.gamemodeActive && (root.isReady); NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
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

                    // ════════════════════════════════════════════════════════
                    // SECCIÓN ETHERNET
                    // ════════════════════════════════════════════════════════
                    ColumnLayout {
                        visible:          WifiState.ethernetConnected
                        Layout.fillWidth: true
                        spacing:          4

                        RowLayout {
                            Layout.fillWidth: true

                            Image {
                                width:         18
                                height:        18
                                Layout.alignment: Qt.AlignVCenter
                                source:        Theme.iconsPath + "ethernet.svg"
                                sourceSize:    Qt.size(18, 18)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization:      1.0
                                    colorizationColor: Theme.color1
                                }
                            }

                            Text {
                                text:  I18n.t("applets.wifi.ethernet")
                                color: Theme.text
                                font { family: Theme.fontFamily; pixelSize: 14; bold: true }
                            }

                            Text {
                                text:             "· " + WifiState.ethernetDevice
                                color:            Theme.text
                                font { family: Theme.fontFamily; pixelSize: 11 }
                                elide:            Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }

                        RowLayout {
                            Layout.fillWidth:  true
                            Layout.leftMargin: 26

                            Text {
                                text:             WifiState.ethernetConnection
                                color:            Theme.text
                                font { family: Theme.fontFamily; pixelSize: 10 }
                                opacity:          0.6
                                elide:            Text.ElideRight
                                Layout.fillWidth: true
                            }

                            Text {
                                text:  WifiState.hasInternet ? I18n.t("common.states.connected") : I18n.t("common.states.no_internet")
                                color: WifiState.hasInternet ? Theme.text : Theme.warning
                                opacity: WifiState.hasInternet ? 0.8 : 1.0
                                font { family: Theme.fontFamily; pixelSize: 10 }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight:   1
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                        }
                    }

                    // ════════════════════════════════════════════════════════
                    // ENCABEZADO WIFI
                    // ════════════════════════════════════════════════════════
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Image {
                            width:         18
                            height:        18
                            Layout.alignment: Qt.AlignVCenter
                            source:        wifiWindow.wifiHeaderIcon()
                            sourceSize:    Qt.size(18, 18)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization:      1.0
                                colorizationColor: Theme.color1
                            }
                        }

                        Text {
                            text:  I18n.t("applets.wifi.title")
                            color: Theme.text
                            font { family: Theme.fontFamily; pixelSize: 14; bold: true }
                            Layout.alignment: Qt.AlignVCenter
                        }

                        Text {
                            visible:          WifiState.isConnected
                            text:             "· " + WifiState.currentSsid
                            color:            Theme.text
                            font { family: Theme.fontFamily; pixelSize: 11 }
                            elide:            Text.ElideRight
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                        }

                        Item {
                            visible:          !WifiState.isConnected
                            Layout.fillWidth: !WifiState.isConnected
                        }

                        // ── Botón rescan ──────────────────────────────────────
                        Rectangle {
                            width:  22
                            height: 18
                            radius: 4
                            Layout.alignment: Qt.AlignVCenter
                            color: rescanHov.containsMouse && root.wifiEnabled && !wifiWindow.scanning
                                ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.22)
                                : "transparent"
                            Behavior on color {
                                enabled: !GamemodeService.gamemodeActive
                                 ColorAnimation { duration: 120 } }

                            Image {
                                id:          rescanIcon
                                width:       13
                                height:      13
                                anchors.centerIn: parent
                                source:      Theme.iconsPath + "refresh.svg"
                                sourceSize:  Qt.size(13, 13)
                                opacity:     (wifiWindow.scanning || !root.wifiEnabled) ? 0.35 : 0.85
                                Behavior on opacity {
                                    enabled: !GamemodeService.gamemodeActive
                                     NumberAnimation { duration: 200 } }
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization:      1.0
                                    colorizationColor: Theme.success
                                }

                                NumberAnimation {
                                    id:       rescanSpin
                                    target:   rescanIcon
                                    property: "rotation"
                                    from:     0
                                    to:       360
                                    duration: 700
                                    loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                                    running:  wifiWindow.scanning
                                    onStopped: rescanIcon.rotation = 0
                                }
                            }

                            HoverHandler { id: rescanHov }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape:  root.wifiEnabled && !wifiWindow.scanning
                                                ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: {
                                    if (!wifiWindow.scanning && root.wifiEnabled) {
                                        rescanProc.running = true
                                    }
                                }
                            }
                        }

                        // ── Switch WiFi on/off ────────────────────────────────
                        Rectangle {
                            id: wifiSwitch
                            visible:        root.wifiAvailable
                            width:          34
                            height:         18
                            radius:         9
                            opacity:        1.0
                            Layout.alignment: Qt.AlignVCenter

                            color: root.wifiEnabled
                                ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.85)
                                : Qt.hsva(Theme.muted.hsvHue,   Theme.muted.hsvSaturation,   Theme.muted.hsvValue,   0.4)
                            Behavior on color {
                                enabled: !GamemodeService.gamemodeActive
                                 ColorAnimation { duration: 200 } }

                            Rectangle {
                                id: switchKnob
                                width:  12
                                height: 12
                                radius: 6
                                color: Theme.text
                                anchors.verticalCenter: parent.verticalCenter
                                x: root.wifiEnabled ? parent.width - width - 3 : 3
                                Behavior on x {
                                    enabled: !GamemodeService.gamemodeActive
                                     NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape:  Qt.PointingHandCursor
                                onClicked: {
                                    Networking.wifiEnabled = !Networking.wifiEnabled
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight:   1
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                    }

                    // ── Mensajes ──────────────────────────────────────────────
                    Item {
                        visible:          !root.wifiAvailable
                        Layout.fillWidth: true
                        height:           48
                        Text {
                            anchors.centerIn:    parent
                            width:               parent.width
                            text:                I18n.t("applets.wifi.no_adapter")
                            color:               Theme.muted
                            font { family: Theme.fontFamily; pixelSize: 12 }
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode:            Text.WordWrap
                        }
                    }

                    Item {
                        visible:          root.wifiAvailable && !root.wifiEnabled
                        Layout.fillWidth: true
                        height:           48
                        Text {
                            anchors.centerIn:    parent
                            text:                I18n.t("applets.wifi.disabled")
                            color:               Theme.muted
                            font { family: Theme.fontFamily; pixelSize: 12 }
                            horizontalAlignment: Text.AlignHCenter
                        }
                    }

                    Text {
                        visible:          root.wifiAvailable && root.wifiEnabled && wifiWindow.rescanning
                        text:             I18n.t("applets.wifi.scanning")
                        color:            Theme.warning
                        font { family: Theme.fontFamily; pixelSize: 11 }
                        Layout.fillWidth: true
                    }

                    Text {
                        visible:             root.wifiAvailable && root.wifiEnabled && !wifiWindow.listing && wifiModel.count === 0
                        text:                I18n.t("applets.wifi.no_networks")
                        color:               Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 12 }
                        horizontalAlignment: Text.AlignHCenter
                        Layout.fillWidth:    true
                    }

                    // ── Lista de redes WiFi ───────────────────────────────────
                    Flickable {
                        id: wifiFlickable
                        visible:          root.wifiAvailable && root.wifiEnabled
                        Layout.fillWidth: true
                        implicitHeight:   Math.max(40, Math.min(wifiModel.count * 42, 280))
                        contentHeight:    netCol.implicitHeight
                        clip:             true
                        property bool _sbVis: wifiSb.size < 1.0

                        ScrollBar.vertical: ScrollBar {
                            id: wifiSb
                            policy: ScrollBar.AsNeeded
                            visible: size < 1.0
                            anchors.topMargin:    2
                            anchors.bottomMargin: 2
                            anchors.rightMargin:  0
                            contentItem: Rectangle {
                                implicitWidth: 4
                                radius:        2
                                color: Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.5)
                            }
                        }

                        WheelHandler {
                            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                            target: null
                            onWheel: event => {
                                var dy = -event.angleDelta.y * 0.5
                                wifiFlickable.contentY = Math.max(0, Math.min(
                                    wifiFlickable.contentHeight - wifiFlickable.height,
                                    wifiFlickable.contentY + dy
                                ))
                            }
                        }

                        Column {
                            id:      netCol
                            width:   parent.width
                            spacing: 2

                            Repeater {
                                model: wifiModel

                                Rectangle {
                                    width:  netCol.width
                                    height: 40
                                    radius: 6
                                    color:  model.inUse
                                            ? (rowMa.containsMouse
                                               ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Math.min(1.0, Theme.success.hsvValue + 0.10), 0.28)
                                               : Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.18))
                                            : (rowMa.containsMouse
                                               ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                                               : "transparent")
                                    Behavior on color {
                                        enabled: !GamemodeService.gamemodeActive
                                         ColorAnimation { duration: 120 } }

                                    RowLayout {
                                        anchors.fill:        parent
                                        anchors.leftMargin:  8
                                        anchors.rightMargin: 14
                                        spacing:             8

                                        Image {
                                            width:            16
                                            height:           16
                                            Layout.alignment: Qt.AlignVCenter
                                            opacity:          model.inUse ? 1.0 : 0.65
                                            source:           Theme.iconsPath + "wifi-"
                                                              + WifiState.signalToLevel(model.signal) + ".svg"
                                            sourceSize:       Qt.size(16, 16)
                                            layer.enabled: true
                                            layer.effect: MultiEffect {
                                                colorization:      1.0
                                                colorizationColor: Theme.color1
                                            }
                                        }

                                        Column {
                                            Layout.fillWidth: true
                                            spacing:          1

                                            Text {
                                                width: parent.width
                                                text:  model.ssid
                                                color: Theme.text
                                                font { family: Theme.fontFamily; pixelSize: 12; bold: model.inUse }
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                visible: model.inUse
                                                text:    WifiState.hasInternet ? I18n.t("common.states.connected") : I18n.t("applets.wifi.connected_no_internet")
                                                color:   WifiState.hasInternet ? Theme.text : Theme.warning
                                                opacity: WifiState.hasInternet ? 0.8 : 1.0
                                                font { family: Theme.fontFamily; pixelSize: 10 }
                                            }
                                        }

                                        Image {
                                            visible:    !wifiWindow.isOpen(model.security)
                                            width:      12
                                            height:     12
                                            source:     Theme.iconsPath + "lock.svg"
                                            sourceSize: Qt.size(12, 12)
                                            opacity:    model.inUse ? 0.9 : 0.5
                                        }
                                    }

                                    MouseArea {
                                        id:           rowMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape:  Qt.PointingHandCursor
                                        onClicked: {
                                            if (model.inUse) return
                                            wifiWindow.tryConnectOrDelegate(model.ssid, model.security)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight:   1
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight:   32
                        radius:           7
                        color: wifiMgrMa.containsMouse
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
                                source: Theme.iconsPath + "wifi-3.svg"
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: Theme.color1
                                }
                            }

                            Text {
                                text:  I18n.t("applets.wifi.manage")
                                color: Theme.color1
                                font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                            }
                        }

                        MouseArea {
                            id:           wifiMgrMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape:  Qt.PointingHandCursor
                            onClicked: {
                                openConfigWifiProc.command = ["/usr/bin/qs", "ipc", "call",
                                    "configApp", "select", "wifi"]
                                openConfigWifiProc.running = true
                                wifiMgrCloseTimer.start()
                            }
                        }
                    }
                } // contentCol
            } // wifiCard
        } // wifiCardContainer
    } // contentComponent
} // AppletPopup
} // Scope
