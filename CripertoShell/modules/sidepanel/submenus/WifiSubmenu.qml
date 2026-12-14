// WifiSubmenu.qml — Vista detallada del menú Wi-Fi (desacoplada de SidePanelContent.qml)

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

Item {
    id: root

    property Item panelRoot: null
    property Item morphingCard: null
    readonly property color contentTextColor: morphingCard ? morphingCard.contentTextColor : Theme.text
    readonly property color activeWifiColor: panelRoot ? panelRoot.activeWifiColor : Theme.surface
    property bool listing: false
    property bool rescanning: false
    readonly property bool scanning: listing || rescanning
    property var listBuffer: []
    property var savedConnections: ({
    })
    property bool _destroyed: false
    readonly property var activeConnectedItem: sidePanelWifiModel.count > 0 && sidePanelWifiModel.get(0).inUse ? sidePanelWifiModel.get(0) : null
    readonly property bool isConnectedToWifi: activeConnectedItem !== null || WifiState.isConnected
    readonly property string activeSsid: activeConnectedItem ? activeConnectedItem.ssid : (WifiState.currentSsid !== "" ? WifiState.currentSsid : "")

    function refreshList() {
        savedProc.running = false;
        savedProc.running = true;
    }

    function parseList() {
        var seen = {
        };
        var connectedItem = null;
        var otherItems = [];
        for (var i = 0; i < listBuffer.length; i++) {
            var line = listBuffer[i];
            var parts = line.split(":");
            if (parts.length < 4)
                continue;

            var inUse = (parts[0] === "*");
            var security = parts[parts.length - 1].trim();
            var signal = parseInt(parts[parts.length - 2], 10);
            var ssid = parts.slice(1, parts.length - 2).join(":");
            if (ssid === "" || isNaN(signal))
                continue;

            if (seen[ssid])
                continue;

            seen[ssid] = true;
            var itemObj = {
                "ssid": ssid,
                "signal": signal,
                "security": security,
                "inUse": inUse
            };
            if (inUse)
                connectedItem = itemObj;
            else
                otherItems.push(itemObj);
        }
        if (connectedItem) {
            WifiState.isConnected = true;
            WifiState.currentSsid = connectedItem.ssid;
        } else if (listBuffer.length > 0) {
            WifiState.isConnected = false;
            WifiState.currentSsid = "";
        }
        var newList = [];
        if (connectedItem)
            newList.push(connectedItem);

        for (var j = 0; j < otherItems.length; j++) {
            newList.push(otherItems[j]);
        }
        for (var k = 0; k < newList.length; k++) {
            if (k < sidePanelWifiModel.count)
                sidePanelWifiModel.set(k, newList[k]);
            else
                sidePanelWifiModel.append(newList[k]);
        }
        while (sidePanelWifiModel.count > newList.length)
            sidePanelWifiModel.remove(newList.length);

    }

    function isOpen(sec) {
        var s = (sec || "").toLowerCase();
        return s === "--" || s === "" || s === "none";
    }

    function isSaved(ssid) {
        return savedConnections[ssid] === true;
    }

    function tryConnectOrDelegate(ssid, security) {
        if (isOpen(security) || isSaved(ssid)) {
            if (isSaved(ssid))
                directConnectProc.command = ["env", "LC_ALL=C", "nmcli", "connection", "up", String(ssid)];
            else
                directConnectProc.command = ["env", "LC_ALL=C", "nmcli", "dev", "wifi", "connect", String(ssid)];
            directConnectProc.running = true;
        } else {
            ConfigAppState.selectWifi(ssid, true);
        }
    }

    Component.onCompleted: {
        if (WifiState.wifiEnabled)
            refreshList();

    }

    Component.onDestruction: {
        _destroyed = true;
        rescanDelayTimer.stop();
        sidePanelWifiPollTimer.stop();
        directConnectProc.running = false;
        rescanProc.running = false;
        savedProc.running = false;
        listProc.running = false;
    }

    ListModel {
        id: sidePanelWifiModel
    }

    Process {
        id: directConnectProc

        command: ["/bin/sh", "-c", "echo"]
        running: false
        onExited: {
            if (root._destroyed)
                return;
            Qt.callLater(() => {
                if (!root._destroyed)
                    root.refreshList();
            });
        }
    }

    Process {
        id: rescanProc

        command: ["env", "LC_ALL=C", "nmcli", "dev", "wifi", "rescan"]
        running: false
        onStarted: root.rescanning = true
        onExited: {
            if (root._destroyed)
                return;
            rescanDelayTimer.restart();
        }
    }

    Timer {
        id: rescanDelayTimer

        interval: 2000
        repeat: false
        onTriggered: {
            if (root._destroyed)
                return;
            root.rescanning = false;
            savedProc.running = false;
            savedProc.running = true;
        }
    }

    Process {
        id: savedProc

        command: ["env", "LC_ALL=C", "nmcli", "-t", "-f", "NAME", "connection", "show"]
        running: false
        onExited: {
            if (root._destroyed)
                return;
            listProc.running = true;
        }

        stdout: SplitParser {
            onRead: (line) => {
                var n = line.trim();
                if (n !== "") {
                    var o = root.savedConnections;
                    o[n] = true;
                    root.savedConnections = o;
                }
            }
        }

    }

    Process {
        id: listProc

        command: ["env", "LC_ALL=C", "nmcli", "-t", "-e", "no", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "dev", "wifi", "list", "--rescan", "no"]
        running: false
        onStarted: {
            root.listBuffer = [];
            root.listing = true;
        }
        onExited: (code) => {
            root.listing = false;
            if (root._destroyed)
                return;
            if (code === 0)
                root.parseList();
        }

        stdout: SplitParser {
            onRead: (line) => {
                if (line.trim() !== "")
                    root.listBuffer.push(line);

            }
        }

    }

    Timer {
        id: sidePanelWifiPollTimer

        interval: 30000
        repeat: true
        running: WifiState.wifiEnabled && root.visible && (root.Window.window ? root.Window.window.visible : false)
        onTriggered: root.refreshList()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 14

        // HEADER VISTA WIFI: [chevron-left.svg] [WI-FI / SSID] [Reload] [Switch Toggle]
        SubmenuHeader {
            contentColor: root.contentTextColor
            backRadius: 8
            backIconSize: 18
            iconSource: {
                if (WifiState.ethernetConnected)
                    return Theme.iconsPath + "ethernet.svg";
                if (!WifiState.wifiEnabled || !WifiState.isConnected)
                    return Theme.iconsPath + "wifi-off.svg";
                if (WifiState.signalLevel === 1)
                    return Theme.iconsPath + "wifi-1.svg";
                if (WifiState.signalLevel === 2)
                    return Theme.iconsPath + "wifi-2.svg";
                return Theme.iconsPath + "wifi-3.svg";
            }
            iconSize: 20
            title: I18n.t("applets.wifi.title", "Wi-Fi").toUpperCase()
            titlePixelSize: Theme.fontSizeTitle
            subtitle: root.scanning ? I18n.t("applets.wifi.scanning", "Buscando redes…") : ""
            subtitleFade: true
            onBackClicked: {
                if (panelRoot)
                    panelRoot.closeWifiMenu();
            }

            // Botón Reload / Rescan
            Rectangle {
                width: 28
                height: 28
                radius: 8
                Layout.alignment: Qt.AlignVCenter
                color: rescanHov.containsMouse && WifiState.wifiEnabled && !root.scanning ? Qt.rgba(root.contentTextColor.r, root.contentTextColor.g, root.contentTextColor.b, 0.14) : "transparent"

                Image {
                    id: sidePanelRescanIcon

                    width: 14
                    height: 14
                    anchors.centerIn: parent
                    source: Theme.iconsPath + "refresh.svg"
                    sourceSize: Qt.size(14, 14)
                    opacity: (root.scanning || !WifiState.wifiEnabled) ? 0.4 : 0.9
                    layer.enabled: visible

                    NumberAnimation {
                        id: sidePanelRescanSpin

                        target: sidePanelRescanIcon
                        property: "rotation"
                        from: 0
                        to: 360
                        duration: 700
                        loops: Animation.Infinite
                        running: root.scanning && root.visible && (root.Window.window ? root.Window.window.visible : false) && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        onStopped: sidePanelRescanIcon.rotation = 0
                    }

                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: root.contentTextColor
                    }

                }

                HoverHandler {
                    id: rescanHov
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: WifiState.wifiEnabled && !root.scanning ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (!root.scanning && WifiState.wifiEnabled)
                            rescanProc.running = true;

                    }
                }

                Behavior on color {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

                    ColorAnimation {
                        duration: 120
                    }

                }

            }

            // Switch ON/OFF
            Rectangle {
                width: 38
                height: 22
                radius: 11
                color: WifiState.wifiEnabled
                    ? Qt.rgba(root.contentTextColor.r, root.contentTextColor.g, root.contentTextColor.b, 0.25)
                    : Qt.rgba(root.contentTextColor.r, root.contentTextColor.g, root.contentTextColor.b, 0.16)

                Rectangle {
                    width: 16
                    height: 16
                    radius: 8
                    color: root.contentTextColor
                    anchors.verticalCenter: parent.verticalCenter
                    x: WifiState.wifiEnabled ? parent.width - width - 3 : 3
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (panelRoot) {
                            panelRoot.toggleWifiRadio();
                        }
                    }
                }

            }

        }

        // Contenido principal de la lista wifi
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Text {
                anchors.centerIn: parent
                width: parent.width - 32
                visible: !WifiState.wifiEnabled
                text: I18n.t("applets.wifi.no_networks", "No hay redes disponibles.")
                color: Qt.rgba(root.contentTextColor.r, root.contentTextColor.g, root.contentTextColor.b, 0.72)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap

                font {
                    family: Theme.fontFamily
                    pixelSize: Theme.fontSizeSubheading
                }

            }

            ScrollView {
                anchors.fill: parent
                visible: WifiState.wifiEnabled
                clip: true

                ColumnLayout {
                    width: parent.width - sidePanelWifiSb.reservedSpace
                    spacing: 8

                    Repeater {
                        model: sidePanelWifiModel

                        delegate: Rectangle {
                            required property var model

                            Layout.fillWidth: true
                            height: 44
                            radius: 12
                            clip: true
                            color: model.inUse ? root.contentTextColor : (itemMa.hovered ? Qt.rgba(root.contentTextColor.r, root.contentTextColor.g, root.contentTextColor.b, 0.12) : "transparent")

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 10

                                Image {
                                    width: 16
                                    height: 16
                                    Layout.alignment: Qt.AlignVCenter
                                    source: Theme.iconsPath + (model.signal > 65 ? "wifi-3.svg" : (model.signal > 35 ? "wifi-2.svg" : "wifi-1.svg"))
                                    sourceSize: Qt.size(16, 16)
                                    layer.enabled: true

                                    layer.effect: MultiEffect {
                                        colorization: 1
                                        colorizationColor: model.inUse ? root.activeWifiColor : root.contentTextColor
                                    }

                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 1

                                    MenuMarqueeText {
                                        Layout.fillWidth: true
                                        text: model.ssid
                                        color: model.inUse ? root.activeWifiColor : root.contentTextColor
                                        pixelSize: Theme.fontSizeBody
                                        bold: model.inUse
                                        gap: 36
                                        active: root.visible
                                        pauseDuration: 1500
                                        msPerPx: 14
                                        minDuration: 2000
                                        elideWhenInactive: false
                                    }

                                    Text {
                                        id: itemSubLabel

                                        readonly property bool showSub: model.inUse || root.isSaved(model.ssid)

                                        text: model.inUse ? I18n.t("common.states.connected", "Conectado") : I18n.t("applets.wifi.saved", "Guardada")
                                        color: model.inUse
                                            ? Qt.rgba(root.activeWifiColor.r, root.activeWifiColor.g, root.activeWifiColor.b, 0.85)
                                            : Qt.rgba(root.contentTextColor.r, root.contentTextColor.g, root.contentTextColor.b, 0.78)
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        visible: opacity > 0
                                        opacity: showSub ? 1 : 0

                                        font {
                                            family: Theme.fontFamily
                                            pixelSize: Theme.fontSizeSmall
                                        }

                                        Behavior on opacity {
                                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

                                            NumberAnimation {
                                                duration: 180
                                                easing.type: Easing.OutCubic
                                            }

                                        }

                                    }

                                }

                                Image {
                                    width: 14
                                    height: 14
                                    visible: !root.isOpen(model.security)
                                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                    source: Theme.iconsPath + "lock.svg"
                                    sourceSize: Qt.size(14, 14)
                                    layer.enabled: true

                                    layer.effect: MultiEffect {
                                        colorization: 1
                                        colorizationColor: model.inUse ? root.activeWifiColor : root.contentTextColor
                                    }

                                }

                            }

                            HoverHandler {
                                id: itemMa
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.tryConnectOrDelegate(model.ssid, model.security)
                            }

                        }

                    }

                }

                ScrollBar.vertical: CustomScrollBar {
                    id: sidePanelWifiSb
                }
            }

        }

        // BOTÓN INFERIOR: [Gestionar WiFi]
        SubmenuManageFooter {
            text: I18n.t("applets.wifi.manage", "Gestionar WiFi")
            configSection: "wifi"
            baseColor: WifiState.wifiEnabled ? root.contentTextColor : Theme.accent
            contentColor: WifiState.wifiEnabled ? root.activeWifiColor : Theme.textOn(Theme.accent)
            fontPixelSize: Theme.fontSizeBody
            solidContrastMode: true
            activeContrast: WifiState.wifiEnabled
        }

    }

}
