import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell.Widgets
import ".."

Scope {
    id: root

    // ── Estado persistente entre aperturas ────────────────────────────────────
    property string currentGovernor:  "schedutil"
    // ── Modos disponibles ─────────────────────────────────────────────────────
    readonly property var modes: [
        { key: "powersave",   labelKey: "common.states.powersave",   icon: "power-saver.svg" },
        { key: "schedutil",   labelKey: "common.states.standard",    icon: "balance.svg"     },
        { key: "performance", labelKey: "common.states.performance", icon: "rocket-launch.svg" }
    ]

    function modeForKey(k) {
        for (var i = 0; i < modes.length; i++)
            if (modes[i].key === k) return modes[i]
        return modes[1]
    }

    // ── Leer governor actual (lectura directa de sysfs, no necesita sudo) ─────
    Process {
        id: getGovernorProc
        command: ["cat", "/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor"]
        running: false
        stdout: SplitParser {
            onRead: (line) => {
                var t = line.trim()
                if (t !== "") root.currentGovernor = t
            }
        }
    }

    // ── Aplicar governor (necesita sudo sin contraseña — ver sudoers al final) ─
    Process {
        id: setGovernorProc
        property string governorArg: ""
        command: ["sudo", "cpupower", "frequency-set", "-g", governorArg]
        running: false
        onExited: getGovernorProc.running = true
    }

    Component.onCompleted: {
        getGovernorProc.running = true
    }

    // Sincroniza popupOpen con BatteryState para que el timer acelere mientras el popup es visible.
    Binding { target: BatteryState; property: "popupOpen"; value: AppletManager.current === "battery" }

    // Polling del governor cada 15 s
    Timer {
        interval:    15000
        running:     true
        repeat:      true
        onTriggered: getGovernorProc.running = true
    }

    Timer {
        id: closeTimer
        interval: 100
        repeat:   false
        onTriggered: AppletManager.close()
    }

    LazyLoader {
        active: AppletManager.current === "battery" || AppletManager.previous === "battery"


        PanelWindow {
            id: batteryWindow

            screen: AppletManager.anchorScreen ?? Quickshell.screens[0]

            WlrLayershell.namespace:     "battery_applet"
            WlrLayershell.layer:         WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            anchors.top:    true
            anchors.bottom: true
            anchors.left:   true
            anchors.right:  true
            exclusiveZone:  0
            color:          "transparent"

            readonly property real _sideMargin: 8
            function clampX(rawX, w) {
                return Math.max(_sideMargin,
                       Math.min(width - w - _sideMargin, rawX))
            }

            readonly property real effectiveAnchorX:
                AppletManager.current === "battery"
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
                    if (AppletManager.current === "battery") _proximityGuard.restart()
                }
            }

            // ── Dismiss por proximidad ─────────────────────────────────────────────────
            MouseArea {
                anchors.fill: parent
                z: 0
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                // Margen = 10% de la dimensión menor de la pantalla, mínimo 80px
                readonly property real _marg: Math.max(80, Math.min(parent.width, parent.height) * 0.10)

                function _checkProx(mx, my) {
                    if (_proximityGuard.running) return
                    if (morphBg.width <= 0 || morphBg.height <= 0) return

                    var minX = morphBg.x - _marg
                    var maxX = morphBg.x + morphBg.width  + _marg
                    var minY = morphBg.y - _marg
                    var maxY = morphBg.y + morphBg.height + _marg

                    // Corredor seguro hacia el MainPanel (barra superior o inferior)
                    if (AppletManager.barAtBottom) maxY = parent.height
                    else                           minY = 0

                    var inZone = mx >= minX && mx <= maxX && my >= minY && my <= maxY
                    if (!inZone) AppletManager.close()
                }

                onPositionChanged: (mouse) => _checkProx(mouse.x, mouse.y)
                onClicked: AppletManager.close()
            }

            // ── FONDO MORFABLE ────────────────────────────────────────────────
            ClippingRectangle {
                id: morphBg

                anchors.top:          AppletManager.barAtBottom ? undefined : parent.top
                anchors.bottom:       AppletManager.barAtBottom ? parent.bottom : undefined
                anchors.topMargin:    AppletManager.barAtBottom ? 0 : (batteryWindow.margins.top + AppletManager.barTopOffset + 5)
                anchors.bottomMargin: AppletManager.barAtBottom ? (batteryWindow.margins.bottom + AppletManager.barBottomOffset + 5) : 0

                property bool skipAnim: true
                property bool _rebound: false

                readonly property real targetX: {
                    var w = batteryCard.width
                    var screenW = AppletManager.anchorScreen ? AppletManager.anchorScreen.width : 1920
                    return AppletManager.calcX(batteryWindow.effectiveAnchorX, w, screenW, batteryWindow._sideMargin)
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
                        width  = Qt.binding(function() { return batteryCard.width  })
                        height = Qt.binding(function() { return batteryCard.height })
                        x      = Qt.binding(function() { return morphBg.targetX   })
                    } else {
                        width  = Qt.binding(function() { return batteryCard.width  })
                        height = Qt.binding(function() { return batteryCard.height })
                        x      = Qt.binding(function() { return morphBg.targetX   })
                        skipAnim = false
                    }
                }

                Component.onCompleted: {
                    width  = AppletManager.prevCardWidth  > 0 ? AppletManager.prevCardWidth  : batteryCard.width
                    height = AppletManager.prevCardHeight > 0 ? AppletManager.prevCardHeight : batteryCard.height
                    var sameScreen = AppletManager.prevAnchorScreen === AppletManager.anchorScreen
                    if (AppletManager.prevAnchorX > 0 && sameScreen) {
                        var screenW = AppletManager.anchorScreen ? AppletManager.anchorScreen.width : 1920
                        x = AppletManager.calcX(AppletManager.prevAnchorX, width, screenW, batteryWindow._sideMargin)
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

            // ── Tarjeta principal (hijo de morphBg, clippeada por él) ──────
            Rectangle {
                id: batteryCard


                width:  200
                height: cardCol.implicitHeight + 24
                radius: 16
                color:  "transparent"

                property bool modeMenuOpen:    false
                property bool modeMenuVisible: false
                property bool showHealth:      false

                onModeMenuOpenChanged: {
                    if (modeMenuOpen)
                        contentDelayTimer.restart()
                    else
                        modeMenuVisible = false
                }

                Timer {
                    id: contentDelayTimer
                    interval: 260
                    repeat:   false
                    onTriggered: batteryCard.modeMenuVisible = true
                }

                function stateLabel() {
                    var s = BatteryState.state
                    if (s === 1) {
                        var w = Math.round(BatteryState.changeRate * 10) / 10
                        if (w > 0) return I18n.t("applets.battery.charging_at") + " " + w + "W"
                        return I18n.t("applets.battery.charging")
                    }
                    if (s === 4) return I18n.t("applets.battery.full")
                    return I18n.t("applets.battery.discharging")
                }

                function timeLabel() {
                    if (BatteryState.estimatedSeconds <= 0) return ""
                    var h = Math.floor(BatteryState.estimatedSeconds / 3600)
                    var m = Math.floor((BatteryState.estimatedSeconds % 3600) / 60)
                    var hUnit = I18n.t("common.units.hour_short", "h")
                    var mUnit = I18n.t("common.units.min_short", "min")
                    if (h > 0 && m > 0) return h + " " + hUnit + " " + m + " " + mUnit
                    if (h > 0)          return h + " " + hUnit
                    return m + " " + mUnit
                }

                Component.onCompleted: {
                    AppletManager.cardWidth  = width
                    AppletManager.cardHeight = height
                }
                onWidthChanged:  AppletManager.cardWidth  = width
                onHeightChanged: AppletManager.cardHeight = height


                MouseArea { anchors.fill: parent; onClicked: {} }

                ColumnLayout {
                    id: cardCol
                    anchors {
                        top:         parent.top
                        left:        parent.left
                        right:       parent.right
                        topMargin:   12
                        leftMargin:  12
                        rightMargin: 12
                    }
                    spacing: 8

                    // ── Encabezado: porcentaje + píldora ─────────────────────
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text:  Math.round(BatteryState.percentage) + "%"
                            color: Theme.text
                            font { family: Theme.fontFamilyRounded; pixelSize: 26; bold: true }
                            Layout.alignment: Qt.AlignVCenter
                        }

                        Item { Layout.fillWidth: true }

                        Item {
                            id: pillItem
                            width:  54
                            height: 26
                            Layout.alignment: Qt.AlignVCenter

                            property bool _isCharging: BatteryState.state === 1
                            property bool _showingHealth: batteryCard.showHealth || !_isCharging

                            Timer {
                                id: healthRevertTimer
                                interval: 3000
                                repeat:   false
                                onTriggered: batteryCard.showHealth = false
                            }

                            ClippingRectangle {
                                anchors.fill: parent
                                radius: height / 2

                                Rectangle {
                                    anchors.fill: parent
                                    color: BatteryState.state === 1
                                        ? Qt.hsva(Theme.color1.hsvHue, Theme.color1.hsvSaturation, Theme.color1.hsvValue * 0.50, 1)
                                        : Qt.hsva(Theme.color15.hsvHue, Theme.color15.hsvSaturation, Theme.color15.hsvValue * 0.40, 1)
                                    Behavior on color { ColorAnimation { duration: 400 } }
                                }

                                Rectangle {
                                    id: pillFillRect
                                    width:        Math.max(0, Math.min(parent.width, parent.width * (BatteryState.percentage / 100)))
                                    height:       parent.height
                                    anchors.left: parent.left
                                    color: BatteryState.state === 1 ? Theme.color1 : Theme.color15
                                    Behavior on width { NumberAnimation { duration: 600; easing.type: Easing.InOutQuad } }
                                    Behavior on color { ColorAnimation { duration: 400 } }
                                }

                                // Split-zone: misma técnica que workspaces en MainPanel.qml
                                Item {
                                    id: splitZone
                                    anchors.fill: parent

                                    property real fillW: pillFillRect.width

                                    property color fillColor:  BatteryState.state === 1 ? Theme.color1 : Theme.color15
                                    property color emptyColor: Qt.hsva(fillColor.hsvHue, fillColor.hsvSaturation,
                                                                   fillColor.hsvValue * (BatteryState.state === 1 ? 0.50 : 0.40), 1)
                                    property color colorOnFill:  (0.299*fillColor.r  + 0.587*fillColor.g  + 0.114*fillColor.b)  > 0.5
                                                                  ? "#111111" : "#ffffff"
                                    property color colorOnEmpty: (0.299*emptyColor.r + 0.587*emptyColor.g + 0.114*emptyColor.b) > 0.5
                                                                  ? "#111111" : "#ffffff"

                                    // Zona izquierda (sobre el relleno)
                                    Item {
                                        clip: true; x: 0; y: 0
                                        width: splitZone.fillW; height: parent.height

                                        Image {
                                            x: (splitZone.width - 14) / 2
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 14; height: 14; sourceSize: Qt.size(14, 14)
                                            source: Theme.iconsPath + "bolt.svg"
                                            opacity: pillItem._isCharging && !batteryCard.showHealth ? 1 : 0
                                            visible: opacity > 0
                                            Behavior on opacity { NumberAnimation { duration: 300 } }
                                            layer.enabled: true
                                            layer.effect: MultiEffect {
                                                colorization: 1.0
                                                colorizationColor: splitZone.colorOnFill
                                            }
                                        }

                                        Row {
                                            id: healthRowRef
                                            x: (splitZone.width - implicitWidth) / 2
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 2
                                            opacity: pillItem._showingHealth && BatteryState.healthPercentage > 0 ? 1 : 0
                                            visible: opacity > 0
                                            Behavior on opacity { NumberAnimation { duration: 300 } }

                                            Image {
                                                width: 10; height: 10; sourceSize: Qt.size(10, 10)
                                                source: Theme.iconsPath + "battery_plus.svg"
                                                anchors.verticalCenter: parent.verticalCenter
                                                layer.enabled: true
                                                layer.effect: MultiEffect {
                                                    colorization: 1.0
                                                    colorizationColor: splitZone.colorOnFill
                                                }
                                            }
                                            Text {
                                                text: Math.round(BatteryState.healthPercentage) + "%"
                                                color: splitZone.colorOnFill
                                                font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                        }
                                    }

                                    // Zona derecha (sobre el vacío)
                                    Item {
                                        clip: true
                                        x: splitZone.fillW; y: 0
                                        width: splitZone.width - splitZone.fillW; height: parent.height

                                        Image {
                                            x: (splitZone.width - 14) / 2 - parent.x
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 14; height: 14; sourceSize: Qt.size(14, 14)
                                            source: Theme.iconsPath + "bolt.svg"
                                            opacity: pillItem._isCharging && !batteryCard.showHealth ? 1 : 0
                                            visible: opacity > 0
                                            Behavior on opacity { NumberAnimation { duration: 300 } }
                                            layer.enabled: true
                                            layer.effect: MultiEffect {
                                                colorization: 1.0
                                                colorizationColor: splitZone.colorOnEmpty
                                            }
                                        }

                                        Row {
                                            x: (splitZone.width - healthRowRef.implicitWidth) / 2 - parent.x
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 2
                                            opacity: pillItem._showingHealth && BatteryState.healthPercentage > 0 ? 1 : 0
                                            visible: opacity > 0
                                            Behavior on opacity { NumberAnimation { duration: 300 } }

                                            Image {
                                                width: 10; height: 10; sourceSize: Qt.size(10, 10)
                                                source: Theme.iconsPath + "battery_plus.svg"
                                                anchors.verticalCenter: parent.verticalCenter
                                                layer.enabled: true
                                                layer.effect: MultiEffect {
                                                    colorization: 1.0
                                                    colorizationColor: splitZone.colorOnEmpty
                                                }
                                            }
                                            Text {
                                                text: Math.round(BatteryState.healthPercentage) + "%"
                                                color: splitZone.colorOnEmpty
                                                font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                        }
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape:  parent._isCharging ? Qt.PointingHandCursor : Qt.ArrowCursor
                                enabled:      parent._isCharging
                                onClicked: {
                                    batteryCard.showHealth = true
                                    healthRevertTimer.restart()
                                }
                            }
                        }
                    }

                    // ── Separador ─────────────────────────────────────────────
                    // Rectangle {
                    //     Layout.fillWidth: true
                    //     implicitHeight:   1
                    //     color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                    // }

                    // ── Texto de estado ───────────────────────────────────────
                    Text {
                        text: {
                            var label = batteryCard.stateLabel()
                            var t     = batteryCard.timeLabel()
                            if (t === "") return label
                            if (BatteryState.state === 1) return label + " · " + t + " " + I18n.t("applets.battery.to_full")
                            return label + " · " + t + " " + I18n.t("applets.battery.remaining")
                        }
                        color: Theme.text
                        font { family: Theme.fontFamily; pixelSize: 12 }
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                    }

                    // ── Separador ─────────────────────────────────────────────
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight:   1
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                    }

                    // ── Selector de modo ──────────────────────────────────────
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight:   28
                        radius:           6
                        color: modeHdrHov.containsMouse
                            ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07)
                            : "transparent"
                        Behavior on color { ColorAnimation { duration: 100 } }

                        HoverHandler { id: modeHdrHov }

                        RowLayout {
                            anchors { fill: parent; leftMargin: 2; rightMargin: 6 }
                            spacing: 6

                            Image {
                                width:            16
                                height:           16
                                Layout.alignment: Qt.AlignVCenter
                                source:           Theme.iconsPath + root.modeForKey(root.currentGovernor).icon
                                sourceSize:       Qt.size(16, 16)
                                layer.enabled:    true
                                layer.effect: MultiEffect {
                                    colorization:      1.0
                                    colorizationColor: Theme.accent
                                }
                            }

                            Text {
                                text:  I18n.t(root.modeForKey(root.currentGovernor).labelKey)
                                color: Theme.text
                                font { family: Theme.fontFamily; pixelSize: 13; bold: true }
                                Layout.fillWidth: true
                            }

                            Text {
                                text:    batteryCard.modeMenuOpen ? "▲" : "▼"
                                color:   Theme.text
                                opacity: 0.45
                                font { family: Theme.fontFamily; pixelSize: 8 }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape:  Qt.PointingHandCursor
                            onClicked:    batteryCard.modeMenuOpen = !batteryCard.modeMenuOpen
                        }
                    }

                    // ── Lista de modos (expandible) ───────────────────────────
                    Item {
                        id: modeListContainer
                        Layout.fillWidth:       true
                        Layout.preferredHeight: 0
                        clip: true

                        Behavior on Layout.preferredHeight { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

                        states: State {
                            name: "open"
                            when: batteryCard.modeMenuOpen
                            PropertyChanges { target: modeListContainer; Layout.preferredHeight: modeListCol.implicitHeight }
                        }

                        opacity: batteryCard.modeMenuVisible ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 80 } }

                        ColumnLayout {
                            id:      modeListCol
                            width:   parent.width
                            spacing: 2

                            Repeater {
                                model: root.modes

                                delegate: Rectangle {
                                    required property var modelData
                                    required property int index

                                    readonly property bool isCurrent: root.currentGovernor === modelData.key

                                    width:          modeListCol.width
                                    implicitHeight: 28
                                    radius:         6
                                    color: isCurrent
                                        ? Qt.hsva(Theme.color2.hsvHue, Theme.color2.hsvSaturation, Theme.color2.hsvValue, 0.18)
                                        : modeItemHov.containsMouse
                                          ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07)
                                          : "transparent"
                                    Behavior on color { ColorAnimation { duration: 100 } }

                                    HoverHandler { id: modeItemHov }

                                    RowLayout {
                                        anchors { fill: parent; leftMargin: 10; rightMargin: 8 }
                                        spacing: 8

                                        Rectangle {
                                            width:        6
                                            height:       6
                                            radius:       3
                                            color:        isCurrent ? Theme.color2 : "transparent"
                                            border.color: isCurrent ? "transparent"
                                                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.25)
                                            border.width: 1
                                        }

                                        Text {
                                            text:  I18n.t(modelData.labelKey)
                                            color: isCurrent ? Theme.color2 : Theme.text
                                            font { family: Theme.fontFamily; pixelSize: 12; bold: isCurrent }
                                            Layout.fillWidth: true
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape:  Qt.PointingHandCursor
                                        onClicked: {
                                            if (!isCurrent) {
                                                root.currentGovernor        = modelData.key
                                                setGovernorProc.governorArg = modelData.key
                                                setGovernorProc.running     = true
                                            }
                                            batteryCard.modeMenuOpen = false
                                        }
                                    }
                                }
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
