// ─────────────────────────────────────────────────────────────────────────────
// WifiSubmenu.qml — Vista detallada del menú Wi-Fi (desacoplada de SidePanelContent.qml)
// ─────────────────────────────────────────────────────────────────────────────

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import quickshell 1.0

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
                directConnectProc.command = ["env", "WSSID=" + String(ssid), "/bin/sh", "-c", 'exec env LC_ALL=C nmcli connection up "$WSSID" 2>&1'];
            else
                directConnectProc.command = ["env", "WSSID=" + String(ssid), "/bin/sh", "-c", 'exec env LC_ALL=C nmcli dev wifi connect "$WSSID" 2>&1'];
            directConnectProc.running = true;
        } else {
            openConfigWifiProc.command = ["/usr/bin/qs", "ipc", "call", "configApp", "selectWifi", ssid, "true"];
            openConfigWifiProc.running = true;
        }
    }

    Component.onCompleted: {
        if (WifiState.wifiEnabled)
            refreshList();

    }

    ListModel {
        id: sidePanelWifiModel
    }

    Process {
        id: directConnectProc

        command: ["/bin/sh", "-c", "echo"]
        running: false
        Component.onDestruction: running = false
        onRunningChanged: {
            if (!running)
                Qt.callLater(() => {
                root.refreshList();
            });

        }
    }

    Process {
        id: openConfigWifiProc

        command: ["/usr/bin/qs", "ipc", "call", "configApp", "select", "wifi"]
        running: false
        Component.onDestruction: running = false
    }

    Process {
        id: rescanProc

        command: ["/bin/sh", "-c", "exec env LC_ALL=C nmcli dev wifi rescan 2>/dev/null"]
        running: false
        Component.onDestruction: running = false
        onRunningChanged: {
            if (running)
                root.rescanning = true;
            else
                rescanDelayTimer.restart();
        }
    }

    Timer {
        id: rescanDelayTimer

        interval: 2000
        repeat: false
        onTriggered: {
            root.rescanning = false;
            savedProc.running = false;
            savedProc.running = true;
        }
    }

    Process {
        id: savedProc

        command: ["/bin/sh", "-c", "exec env LC_ALL=C nmcli -t -f NAME connection show 2>/dev/null"]
        running: false
        Component.onDestruction: running = false
        onRunningChanged: {
            if (!running)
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

        command: ["/bin/sh", "-c", "exec env LC_ALL=C nmcli -t -e no -f IN-USE,SSID,SIGNAL,SECURITY dev wifi list --rescan no 2>/dev/null"]
        running: false
        Component.onDestruction: running = false
        onRunningChanged: {
            if (running) {
                root.listBuffer = [];
                root.listing = true;
            } else {
                root.parseList();
                root.listing = false;
            }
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

        // ── HEADER VISTA WIFI: [chevron-left.svg] [WI-FI / SSID] [Reload] [Switch Toggle]
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                width: 32
                height: 32
                radius: 8
                clip: true
                color: Qt.rgba(1, 1, 1, 0.12)

                Image {
                    anchors.centerIn: parent
                    width: 18
                    height: 18
                    source: Theme.iconsPath + "chevron-left.svg"
                    sourceSize: Qt.size(18, 18)
                    layer.enabled: true

                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: root.contentTextColor
                    }

                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (panelRoot) {
                            panelRoot.closeWifiMenu();
                        }
                    }
                }

            }

            Image {
                width: 20
                height: 20
                source: {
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
                sourceSize: Qt.size(20, 20)
                layer.enabled: true

                layer.effect: MultiEffect {
                    colorization: 1
                    colorizationColor: root.contentTextColor
                }

            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 1

                Text {
                    text: "WI-FI"
                    color: root.contentTextColor
                    Layout.fillWidth: true
                    elide: Text.ElideRight

                    font {
                        family: Theme.fontFamily
                        pixelSize: Theme.fontSizeTitle
                        bold: true
                    }

                }

                Text {
                    id: headerSubLabel

                    readonly property string stateText: {
                        if (root.scanning)
                            return I18n.t("applets.wifi.scanning", "Buscando redes…");

                        return "";
                    }

                    text: stateText
                    color: Qt.hsva(root.contentTextColor.hsvHue, root.contentTextColor.hsvSaturation, root.contentTextColor.hsvValue, 0.7)
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    visible: opacity > 0
                    opacity: stateText !== "" ? 1 : 0

                    font {
                        family: Theme.fontFamily
                        pixelSize: Theme.fontSizeSmall
                    }

                    Behavior on opacity {
                        enabled: Theme.animationsEnabled

                        NumberAnimation {
                            duration: 180
                            easing.type: Easing.OutCubic
                        }

                    }

                }

            }

            // Botón Reload / Rescan
            Rectangle {
                width: 28
                height: 28
                radius: 8
                Layout.alignment: Qt.AlignVCenter
                color: rescanHov.containsMouse && WifiState.wifiEnabled && !root.scanning ? Qt.rgba(1, 1, 1, 0.18) : "transparent"

                Image {
                    id: sidePanelRescanIcon

                    width: 14
                    height: 14
                    anchors.centerIn: parent
                    source: Theme.iconsPath + "refresh.svg"
                    sourceSize: Qt.size(14, 14)
                    opacity: (root.scanning || !WifiState.wifiEnabled) ? 0.4 : 0.9
                    layer.enabled: true

                    NumberAnimation {
                        id: sidePanelRescanSpin

                        target: sidePanelRescanIcon
                        property: "rotation"
                        from: 0
                        to: 360
                        duration: 700
                        loops: Animation.Infinite
                        running: root.scanning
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
                    enabled: Theme.animationsEnabled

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
                color: WifiState.wifiEnabled ? Qt.rgba(1, 1, 1, 0.35) : Qt.rgba(0, 0, 0, 0.4)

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

        // ── CONTENIDO PRINCIPAL DE LA LISTA WIFI ─────────────────────────────
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Text {
                anchors.centerIn: parent
                width: parent.width - 32
                visible: !WifiState.wifiEnabled
                text: I18n.t("applets.wifi.no_networks", "No hay redes disponibles.")
                color: Qt.hsva(root.contentTextColor.hsvHue, root.contentTextColor.hsvSaturation, root.contentTextColor.hsvValue, 0.6)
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
                    width: parent.width
                    spacing: 8

                    Repeater {
                        model: sidePanelWifiModel

                        delegate: Rectangle {
                            required property var model

                            Layout.fillWidth: true
                            height: 44
                            radius: 12
                            clip: true
                            color: model.inUse ? root.contentTextColor : (itemMa.hovered ? Qt.rgba(1, 1, 1, 0.14) : "transparent")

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

                                    Item {
                                        id: ssidClip

                                        readonly property bool overflows: ssidTextA.implicitWidth > ssidClip.width
                                        readonly property real gap: 36
                                        readonly property real stride: ssidTextA.implicitWidth + gap
                                        property real offset: 0

                                        Layout.fillWidth: true
                                        height: ssidTextA.implicitHeight
                                        clip: true

                                        Text {
                                            id: ssidTextA

                                            x: ssidClip.overflows ? ssidClip.offset : 0
                                            text: model.ssid
                                            color: model.inUse ? root.activeWifiColor : root.contentTextColor
                                            onTextChanged: ssidClip.offset = 0

                                            font {
                                                family: Theme.fontFamily
                                                pixelSize: Theme.fontSizeBody
                                                bold: model.inUse
                                            }

                                        }

                                        Text {
                                            x: ssidClip.overflows ? ssidClip.offset + ssidClip.stride : 0
                                            visible: ssidClip.overflows
                                            text: ssidTextA.text
                                            color: ssidTextA.color
                                            font: ssidTextA.font
                                        }

                                        SequentialAnimation on offset {
                                            running: ssidClip.overflows && Theme.animationsEnabled && root.visible
                                            loops: Animation.Infinite

                                            PauseAnimation {
                                                duration: 1500
                                            }

                                            NumberAnimation {
                                                from: 0
                                                to: -ssidClip.stride
                                                duration: Math.max(2000, ssidClip.stride * 14)
                                                easing.type: Easing.Linear
                                            }

                                        }

                                    }

                                    Text {
                                        id: itemSubLabel

                                        readonly property bool showSub: model.inUse || root.isSaved(model.ssid)

                                        text: model.inUse ? I18n.t("common.states.connected", "Conectado") : I18n.t("applets.wifi.saved", "Guardada")
                                        color: model.inUse ? Qt.hsva(root.activeWifiColor.hsvHue, root.activeWifiColor.hsvSaturation, root.activeWifiColor.hsvValue, 0.8) : Qt.hsva(root.contentTextColor.hsvHue, root.contentTextColor.hsvSaturation, root.contentTextColor.hsvValue, 0.7)
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        visible: opacity > 0
                                        opacity: showSub ? 1 : 0

                                        font {
                                            family: Theme.fontFamily
                                            pixelSize: Theme.fontSizeSmall
                                        }

                                        Behavior on opacity {
                                            enabled: Theme.animationsEnabled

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

                ScrollBar.vertical: ScrollBar {
                    id: sidePanelWifiSb

                    policy: GeneralConfig.hideScrollbars ? ScrollBar.AlwaysOff : ScrollBar.AsNeeded
                    visible: !GeneralConfig.hideScrollbars && (size < 1)
                    width: 4
                    anchors.right: parent.right
                    anchors.rightMargin: 0

                    contentItem: Rectangle {
                        implicitWidth: 4
                        radius: 2
                        color: Qt.hsva(root.contentTextColor.hsvHue, root.contentTextColor.hsvSaturation, root.contentTextColor.hsvValue, 0.4)
                    }

                }

            }

        }

        // ── BOTÓN INFERIOR: [Gestionar WiFi] ─────────────────────────
        Rectangle {
            id: gestionBtn

            readonly property color btnBaseBg: WifiState.wifiEnabled ? root.contentTextColor : Theme.accent
            readonly property color btnContentColor: WifiState.wifiEnabled ? root.activeWifiColor : Theme.textOn(Theme.accent)

            Layout.fillWidth: true
            height: 42
            radius: 12
            clip: true
            color: WifiState.wifiEnabled ? (gestionMa.pressed ? Qt.hsva(btnBaseBg.hsvHue, btnBaseBg.hsvSaturation, Math.max(0, btnBaseBg.hsvValue - 0.1), 0.95) : (gestionHov.containsMouse ? Qt.hsva(btnBaseBg.hsvHue, btnBaseBg.hsvSaturation, Math.min(1, btnBaseBg.hsvValue + 0.08), 0.9) : btnBaseBg)) : (gestionMa.pressed ? Qt.hsva(btnBaseBg.hsvHue, btnBaseBg.hsvSaturation, Math.max(0, btnBaseBg.hsvValue - 0.12), 0.9) : (gestionHov.containsMouse ? Qt.hsva(btnBaseBg.hsvHue, btnBaseBg.hsvSaturation, Math.min(1, btnBaseBg.hsvValue + 0.08), 0.95) : btnBaseBg))

            RowLayout {
                anchors.centerIn: parent
                spacing: 6

                Image {
                    width: 14
                    height: 14
                    source: Theme.iconsPath + "settings.svg"
                    sourceSize: Qt.size(14, 14)
                    layer.enabled: true

                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: gestionBtn.btnContentColor
                    }

                }

                Text {
                    text: I18n.t("applets.wifi.manage", "Gestionar WiFi")
                    color: gestionBtn.btnContentColor

                    font {
                        family: Theme.fontFamily
                        pixelSize: Theme.fontSizeBody
                        bold: true
                    }

                }

            }

            HoverHandler {
                id: gestionHov
            }

            MouseArea {
                id: gestionMa

                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: openConfigWifiProc.running = true
            }

            Behavior on color {
                enabled: Theme.animationsEnabled

                ColorAnimation {
                    duration: 120
                }

            }

        }

    }

}
