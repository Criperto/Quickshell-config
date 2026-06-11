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

    // ─────────────────────────────────────────────────────────────────────────
    LazyLoader {
        active: AppletManager.current === "bluetooth" || AppletManager.previous === "bluetooth"

        PanelWindow {
            id: btWindow

            screen: AppletManager.anchorScreen ?? Quickshell.screens[0]

            WlrLayershell.namespace:     "bluetooth_applet"
            WlrLayershell.layer:         WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            anchors.top:    true
            anchors.bottom: true
            anchors.left:   true
            anchors.right:  true
            exclusiveZone:  0
            color: "transparent"

            readonly property real _sideMargin: 8
            function clampX(rawX, w) {
                return Math.max(_sideMargin,
                       Math.min(width - w - _sideMargin, rawX))
            }

            readonly property real effectiveAnchorX:
                AppletManager.current === "bluetooth"
                    ? AppletManager.anchorX
                    : AppletManager.prevAnchorX

            // ── Safety timer: evita cierre inmediato al abrir ──────────────────────────
            Timer {
                id: _proximityGuard
                interval: 300
                running: false
                repeat: false
            }
            // Reiniciar el guard cada vez que el applet se abre
            Connections {
                target: AppletManager
                function onCurrentChanged() {
                    if (AppletManager.current === "bluetooth") _proximityGuard.restart()
                }
            }

            // ── Dismiss por proximidad ─────────────────────────────────────────────────
            MouseArea {
                anchors.fill: parent
                z: 0
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                readonly property real _marg: Math.max(80, Math.min(parent.width, parent.height) * 0.10)

                function _checkProx(mx, my) {
                    if (_proximityGuard.running) return
                    if (morphBg.width <= 0 || morphBg.height <= 0) return

                    var minX = morphBg.x - _marg
                    var maxX = morphBg.x + morphBg.width  + _marg
                    var minY = morphBg.y - _marg
                    var maxY = morphBg.y + morphBg.height + _marg

                    if (AppletManager.barAtBottom) maxY = parent.height
                    else                           minY = 0

                    var inZone = mx >= minX && mx <= maxX && my >= minY && my <= maxY
                    if (!inZone) AppletManager.close()
                }

                onPositionChanged: (mouse) => _checkProx(mouse.x, mouse.y)
                onClicked: AppletManager.close()
            }

            property bool loading:     false
            property bool firstLoad:   false
            property bool isReady:     false

            Timer {
                id: readyTimer
                interval: 50
                onTriggered: {
                    btWindow.isReady = true
                    if (AppletManager.prevCardWidth > 0) {
                        morphBg.height = Qt.binding(function() { return btCard.height })
                    } else {
                        morphBg.skipAnim = false
                    }
                }
            }

            Component.onCompleted: readyTimer.start()

            // ── FONDO MORFABLE ───────────────────────────────────────────────
            ClippingRectangle {
                id: morphBg

                anchors.top:          AppletManager.barAtBottom ? undefined : parent.top
                anchors.bottom:       AppletManager.barAtBottom ? parent.bottom : undefined
                anchors.topMargin:    AppletManager.barAtBottom ? 0 : (btWindow.margins.top + AppletManager.barTopOffset + 5)
                anchors.bottomMargin: AppletManager.barAtBottom ? (btWindow.margins.bottom + AppletManager.barBottomOffset + 5) : 0

                opacity: (AppletManager.prevCardWidth === 0 && !btWindow.isReady) ? 0.0 : 1.0
                Behavior on opacity { NumberAnimation { duration: 150 } }

                property bool skipAnim: true
                property bool _rebound: false

                readonly property real targetX: {
                    var w = btCard.width
                    var screenW = AppletManager.anchorScreen ? AppletManager.anchorScreen.width : 1920
                    return AppletManager.calcX(btWindow.effectiveAnchorX, w, screenW, btWindow._sideMargin)
                }
                x: targetX
                Behavior on x      { enabled: !morphBg.skipAnim; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on width  { enabled: !morphBg.skipAnim; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on height { enabled: !morphBg.skipAnim; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

                radius: 16
                color: BarStyleConfig.appletBgColor

                function rebindWhenReady() {
                    if (_rebound || parent.width <= 0) return
                    _rebound = true
                    var hasPrev = AppletManager.prevAnchorX > 0
                                && AppletManager.prevAnchorScreen === AppletManager.anchorScreen
                    if (hasPrev) {
                        skipAnim = false
                        width = Qt.binding(function() { return btCard.width })
                        if (AppletManager.prevCardWidth === 0)
                            height = Qt.binding(function() { return btCard.height })
                        x = Qt.binding(function() { return morphBg.targetX })
                    } else {
                        width = Qt.binding(function() { return btCard.width })
                        if (AppletManager.prevCardWidth === 0)
                            height = Qt.binding(function() { return btCard.height })
                        x = Qt.binding(function() { return morphBg.targetX })
                        if (btWindow.isReady) skipAnim = false
                    }
                }

                Component.onCompleted: {
                    width  = AppletManager.prevCardWidth  > 0 ? AppletManager.prevCardWidth  : btCard.width
                    height = AppletManager.prevCardHeight > 0 ? AppletManager.prevCardHeight : btCard.height
                    var sameScreen = AppletManager.prevAnchorScreen === AppletManager.anchorScreen
                    if (AppletManager.prevAnchorX > 0 && sameScreen) {
                        var screenW = AppletManager.anchorScreen ? AppletManager.anchorScreen.width : 1920
                        x = AppletManager.calcX(AppletManager.prevAnchorX, width, screenW, btWindow._sideMargin)
                    } else {
                        var screenW = AppletManager.anchorScreen ? AppletManager.anchorScreen.width : 1920
                        x = parent.width > 0 ? targetX : AppletManager.calcX(AppletManager.anchorX, width, screenW, 8)
                    }
                    rebindWhenReady()
                }

                Connections {
                    target: morphBg.parent
                    function onWidthChanged() { morphBg.rebindWhenReady() }
                }

            // ── Tarjeta ───────────────────────────────────────────────────
            Rectangle {
                id: btCard

                opacity: (AppletManager.prevCardWidth === 0 && !btWindow.isReady) ? 0.0 : 1.0
                Behavior on opacity { NumberAnimation { duration: 150 } }

                width:  280
                height: contentCol.implicitHeight + 24
                Behavior on height { enabled: btWindow.isReady; NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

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
                            Behavior on color { ColorAnimation { duration: 200 } }

                            Rectangle {
                                width: 12; height: 12; radius: 6
                                color: Theme.text
                                anchors.verticalCenter: parent.verticalCenter
                                x: root.btEnabled ? parent.width - width - 3 : 3
                                Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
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
                                        Behavior on color { ColorAnimation { duration: 120 } }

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
                                                Behavior on color { ColorAnimation { duration: 100 } }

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
                            visible:             !btWindow.loading && deviceRepeater.count === 0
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
                        Behavior on color { ColorAnimation { duration: 120 } }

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

            } // morphBg

        }
    }
}
