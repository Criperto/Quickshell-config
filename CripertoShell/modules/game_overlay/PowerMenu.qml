import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell.Io
import Quickshell.Widgets
import CripertoShell 1.0

Item {
    id: powerMenu

    // ── Metadata para auto-descubrimiento (no modificar el formato) ───────────
    readonly property string menuIcon:  "battery"
    readonly property string menuLabel: I18n.t("gameoverlay.power.menu_label", "Energía")

    readonly property string currentGovernor: CpuPowerService.currentGovernor

    // ── TDP ──────────────────────────────────────────────────────────────────
    property bool   _hasTdp:         false
    property int    stapmW:          15
    property int    slowW:           20
    property int    fastW:           25
    property int    maxW:            30
    property string tdpProfile:      "bal"     // eco | bal | turbo | custom
    property bool   tdpSliderActive: false
    readonly property string tdpSimFile: Theme.homeDir + "/.config/quickshell/tdp_sim.txt"

    // Offset de keyIndex donde arrancan los dispositivos BT
    readonly property int btKeyOffset: powerMenu.modes.length + (powerMenu._hasTdp ? 4 : 0)

    // Índice resaltado por teclado (sincronizado con el governor activo)
    property int keyIndex: 0

    // Indica si el input de teclado está en este hijo (lo setea el padre via Loader).
    // Cuando es false, no se muestra el highlight de keyIndex (foco está en el sidebar padre).
    property bool inputFocused: true
    // true cuando el foco de teclado está sobre el botón "Desconectar" del dispositivo expandido
    property bool disconnectFocused: false
    onCurrentGovernorChanged: {
        for (var i = 0; i < modes.length; i++) {
            if (modes[i].key === currentGovernor || modes[i].legacyKey === currentGovernor) { keyIndex = i; break }
        }
    }
    // Si se colapsa el dispositivo, sacamos el foco del botón desconectar
    onExpandedMacChanged: {
        if (expandedMac === "") disconnectFocused = false
    }

    // ── Navegación por teclado (recibe eventos via Keys.forwardTo del padre) ──
    Keys.onPressed: event => {
        var modesEnd = powerMenu.modes.length
        var tdpEnd   = modesEnd + (powerMenu._hasTdp ? 4 : 0)
        var total    = tdpEnd + powerMenu.btDevices.length

        // ── Modo slider TDP activo: ←→ ajustan, otras teclas salen ──────────
        if (powerMenu.tdpSliderActive) {
            if (event.key === Qt.Key_Left) {
                powerMenu.setStapmCustom(Math.max(5, powerMenu.stapmW - 1))
                event.accepted = true
            } else if (event.key === Qt.Key_Right) {
                powerMenu.setStapmCustom(Math.min(powerMenu.maxW, powerMenu.stapmW + 1))
                event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Space ||
                       event.key === Qt.Key_Up    || event.key === Qt.Key_Down) {
                powerMenu.tdpSliderActive = false
                event.accepted = true
            }
            return
        }

        // Rango índices presets TDP (eco/bal/turbo)
        var inPresets = powerMenu._hasTdp
            && keyIndex >= modesEnd
            && keyIndex <  modesEnd + 3

        if (event.key === Qt.Key_Down) {
            if (inPresets) {
                // Presets → slider
                keyIndex = modesEnd + 3
                event.accepted = true
                return
            }
            if (powerMenu.disconnectFocused) {
                // Salir del botón desconectar → siguiente dispositivo (o wrap)
                powerMenu.disconnectFocused = false
                powerMenu.expandedMac = ""
                keyIndex = (keyIndex + 1) % total
            } else if (keyIndex >= tdpEnd) {
                var bi  = keyIndex - tdpEnd
                var dev = powerMenu.btDevices[bi]
                if (dev && powerMenu.expandedMac === dev.mac) {
                    // Dispositivo expandido → bajar al botón desconectar
                    powerMenu.disconnectFocused = true
                } else {
                    keyIndex = (keyIndex + 1) % total
                }
            } else {
                keyIndex = (keyIndex + 1) % total
            }
            event.accepted = true
        } else if (event.key === Qt.Key_Up) {
            if (inPresets) {
                // Presets → último governor
                keyIndex = modesEnd - 1
                event.accepted = true
                return
            }
            if (powerMenu.disconnectFocused) {
                // Volver al dispositivo expandido
                powerMenu.disconnectFocused = false
            } else {
                if (keyIndex >= tdpEnd) {
                    var bi2 = keyIndex - tdpEnd - 1
                    if (bi2 >= 0) {
                        var prevDev = powerMenu.btDevices[bi2]
                        if (prevDev && powerMenu.expandedMac === prevDev.mac) {
                            // El anterior está expandido → ir a su botón desconectar
                            powerMenu.disconnectFocused = true
                            keyIndex = keyIndex - 1
                            event.accepted = true
                            return
                        }
                    }
                }
                keyIndex = (keyIndex - 1 + total) % total
            }
            event.accepted = true
        } else if (event.key === Qt.Key_Left) {
            // En presets TDP: mover izquierda (no wrap, edge bubblea al padre)
            if (inPresets && keyIndex > modesEnd) {
                keyIndex--
                event.accepted = true
            }
        } else if (event.key === Qt.Key_Right) {
            // En presets TDP: mover derecha (no wrap, edge bubblea al padre)
            if (inPresets && keyIndex < modesEnd + 2) {
                keyIndex++
                event.accepted = true
            }
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Space) {
            if (powerMenu.disconnectFocused) {
                // Ejecutar desconexión del dispositivo expandido
                var mac = powerMenu.expandedMac
                powerMenu.disconnectFocused = false
                powerMenu.expandedMac = ""
                powerMenu.btDisconnect(mac)
            } else if (keyIndex < modesEnd) {
                CpuPowerService.setGovernor(modes[keyIndex].key)
            } else if (keyIndex < tdpEnd) {
                // TDP: 0..2 = presets, 3 = slider
                var ti = keyIndex - modesEnd
                if (ti < 3) {
                    var pkey = ["eco", "bal", "turbo"][ti]
                    var p    = powerMenu.presetFor(pkey, powerMenu.maxW)
                    powerMenu.applyPreset(pkey, p.stapm, p.slow, p.fast)
                } else {
                    powerMenu.tdpSliderActive = true
                }
            } else {
                var bi3  = keyIndex - tdpEnd
                var dev3 = powerMenu.btDevices[bi3]
                if (dev3)
                    powerMenu.expandedMac = (powerMenu.expandedMac === dev3.mac) ? "" : dev3.mac
            }
            event.accepted = true
        }
        // Left/Right y Escape NO se aceptan aquí → suben al GameOverlay
    }

    readonly property var modes: {
        var list = []
        var svcModes = CpuPowerService.modes || []
        for (var i = 0; i < svcModes.length; i++) {
            var m = svcModes[i]
            var lbl = m.labelKey ? I18n.t(m.labelKey) : (m.label || m.key)
            var ico = m.icon ? m.icon.replace(/\.svg$/, "") : "help"
            list.push({
                key: m.key,
                legacyKey: m.legacyKey || m.key,
                label: lbl,
                icon: ico
            })
        }
        if (list.length > 0) return list
        return [
            { key: "power-saver", legacyKey: "powersave", label: I18n.t("gameoverlay.power.powersave", "Ahorro de energía"), icon: "power-saver" },
            { key: "balanced",    legacyKey: "schedutil", label: I18n.t("gameoverlay.power.schedutil", "Estándar"),          icon: "balance" }
        ]
    }

    Component.onCompleted: {
        CpuPowerService.refresh()
        if (BatteryState.hasBattery) _hasBattery = true
        btListProc.running = true
        tdpReadProc.running = true
    }

    // Latch: una vez que se detecta batería no vuelve a ocultarse (evita parpadeo al inicio)
    property bool _hasBattery: false
    Connections {
        target: BatteryState
        function onHasBatteryChanged() {
            if (BatteryState.hasBattery) powerMenu._hasBattery = true
        }
    }


    // ── Bluetooth: dispositivos conectados con batería ───────────────────────
    property string expandedMac: ""
    property var    btDevices:   []
    property var    _btBuffer:   []

    function deviceIcon(name) {
        var n = name.toLowerCase()
        if (n.includes("headphone") || n.includes("auricular") ||
            n.includes("buds") || n.includes("wh-") || n.includes("wf-") ||
            n.includes("bose") || n.includes("sony") || n.includes("jbl"))
            return Theme.iconsPath + "headphones.svg"
        if (n.includes("mouse") || n.includes("ratón"))
            return Theme.iconsPath + "mouse.svg"
        if (n.includes("keyboard") || n.includes("teclado"))
            return Theme.iconsPath + "keyboard.svg"
        if (n.includes("phone") || n.includes("iphone") || n.includes("android"))
            return Theme.iconsPath + "phone.svg"
        return Theme.iconsPath + "bluetooth.svg"
    }

    function btDisconnect(mac) {
        // Pasar MAC como positional $1 — sh no re-parsea, evita inyección
        btDisconnectProc.command = ["/bin/sh", "-c",
            "bluetoothctl disconnect \"$1\" 2>&1", "_", mac]
        btDisconnectProc.running = true
    }

    // ── TDP helpers ──────────────────────────────────────────────────────────
    // Calcula valores de un preset según el cap del SoC (maxW).
    //   eco:   piso 8W o 40% del cap (lo menor); slow=stapm+2, fast=stapm+4
    //   bal:   60% del cap; slow=stapm*1.33, fast=stapm*1.66 (convención AMD)
    //   turbo: 100% del cap; chip thermal throttle hace el resto
    function presetFor(key, m) {
        if (key === "eco") {
            var s = Math.min(8, Math.round(m * 0.40))
            return { stapm: s,
                     slow:  Math.min(m, s + 2),
                     fast:  Math.min(m, s + 4) }
        }
        if (key === "bal") {
            var b = Math.round(m * 0.60)
            return { stapm: b,
                     slow:  Math.min(m, Math.round(b * 1.33)),
                     fast:  Math.min(m, Math.round(b * 1.66)) }
        }
        // turbo
        return { stapm: m, slow: m, fast: m }
    }

    function _refreshTdpProfile() {
        var keys = ["eco", "bal", "turbo"]
        for (var i = 0; i < keys.length; i++) {
            var p = presetFor(keys[i], maxW)
            if (stapmW === p.stapm && slowW === p.slow && fastW === p.fast) {
                tdpProfile = keys[i]
                return
            }
        }
        tdpProfile = "custom"
    }

    function applyPreset(key, s, sl, f) {
        stapmW     = s
        slowW      = sl
        fastW      = f
        tdpProfile = key
        tdpWriteDebounce.restart()
    }

    function setStapmCustom(w) {
        stapmW     = w
        slowW      = Math.min(maxW, w + 5)
        fastW      = Math.min(maxW, w + 10)
        tdpProfile = "custom"
        tdpWriteDebounce.restart()
    }

    Process {
        id: btListProc
        command: ["/bin/sh", "-c",
            "bluetoothctl devices Connected 2>/dev/null | while read _ mac name; do " +
            "  bat=$(bluetoothctl info \"$mac\" 2>/dev/null | grep -i \'Battery Percentage\' | grep -oP \'(?<=\\()[0-9]+\'); " +
            "  [ -n \"$bat\" ] && printf \'DEV:%s:%s:%s\\n\' \"$mac\" \"$bat\" \"$name\"; " +
            "done"
        ]
        running: false
        stdout: SplitParser {
            onRead: line => {
                powerMenu._btBuffer.push(line.trim())
            }
        }
        onRunningChanged: {
            if (running) {
                powerMenu._btBuffer = []
            } else {
                var devs = []
                for (var i = 0; i < powerMenu._btBuffer.length; i++) {
                    var l = powerMenu._btBuffer[i]
                    if (!l.startsWith("DEV:")) continue
                    var rest  = l.substring(4)        // AA:BB:CC:DD:EE:FF:bat:name
                    var mac   = rest.substring(0, 17)  // AA:BB:CC:DD:EE:FF
                    var rest2 = rest.substring(18)     // bat:name
                    var colon = rest2.indexOf(":")
                    var bat   = parseInt(rest2.substring(0, colon))
                    var name  = rest2.substring(colon + 1).trim()
                    if (!isNaN(bat) && name.length > 0)
                        devs.push({ mac: mac, battery: bat, name: name })
                }
                powerMenu.btDevices = devs
            }
        }
    }

    Process {
        id: btDisconnectProc
        command: ["/bin/sh", "-c", "echo"]
        running: false
        onRunningChanged: {
            if (!running) Qt.callLater(() => { btListProc.running = true })
        }
    }

    Timer {
        id: btPollTimer
        interval: 5000
        repeat:   true
        running:  powerMenu.visible && (powerMenu.Window.window ? powerMenu.Window.window.visible : false)
        onTriggered: { if (!btListProc.running) btListProc.running = true }
    }

    // ── TDP: leer (sim file con prioridad, fallback ryzenadj) ────────────────
    Process {
        id: tdpReadProc
        running: false
        command: ["bash", "-c",
            'SIM="' + powerMenu.tdpSimFile + '"; ' +
            'if [ -f "$SIM" ]; then cat "$SIM"; ' +
            'elif command -v ryzenadj >/dev/null 2>&1; then ' +
            'ryzenadj -i 2>/dev/null | awk -F"|" \'' +
            '/STAPM LIMIT/{gsub(/ /,"",$2); s=$2} ' +
            '/PPT LIMIT FAST/{gsub(/ /,"",$2); f=$2} ' +
            '/PPT LIMIT SLOW/{gsub(/ /,"",$2); l=$2} ' +
            '/TDP LIMIT/{gsub(/ /,"",$2); m=$2} ' +
            'END{if (s+0 > 0) printf "STAPM=%d SLOW=%d FAST=%d MAX=%d\\n",s,l,f,m}\'; ' +
            'fi'
        ]
        stdout: SplitParser {
            onRead: line => {
                var t = line.trim()
                if (t === "") return
                var parts = t.split(/\s+/)
                for (var i = 0; i < parts.length; i++) {
                    var kv = parts[i].split("=")
                    if (kv.length !== 2) continue
                    var v = parseInt(kv[1])
                    if (isNaN(v)) continue
                    switch (kv[0]) {
                        case "STAPM": powerMenu.stapmW = v; break
                        case "SLOW":  powerMenu.slowW  = v; break
                        case "FAST":  powerMenu.fastW  = v; break
                        case "MAX":   powerMenu.maxW   = v; break
                    }
                }
                powerMenu._hasTdp = true
                powerMenu._refreshTdpProfile()
            }
        }
    }

    // ── TDP: escribir (sim file o sudo ryzenadj) ─────────────────────────────
    Process {
        id: tdpWriteProc
        running: false
        onExited: { if (!tdpReadProc.running) tdpReadProc.running = true }
    }

    Timer {
        id: tdpWriteDebounce
        interval: 250
        repeat:   false
        onTriggered: {
            tdpWriteProc.command = ["bash", "-c",
                'SIM="' + powerMenu.tdpSimFile + '"; ' +
                'if [ -f "$SIM" ]; then ' +
                'echo "STAPM=' + powerMenu.stapmW + ' SLOW=' + powerMenu.slowW +
                ' FAST=' + powerMenu.fastW + ' MAX=' + powerMenu.maxW + '" > "$SIM"; ' +
                'else ' +
                'sudo ryzenadj --stapm-limit=' + (powerMenu.stapmW * 1000) +
                ' --slow-limit=' + (powerMenu.slowW * 1000) +
                ' --fast-limit=' + (powerMenu.fastW * 1000) + ' >/dev/null 2>&1; ' +
                'fi'
            ]
            tdpWriteProc.running = true
        }
    }

    Timer {
        id: tdpPollTimer
        interval: 5000
        repeat:   true
        running:  powerMenu.visible && (powerMenu.Window.window ? powerMenu.Window.window.visible : false)
        onTriggered: {
            if (tdpReadProc.running)       return
            if (tdpWriteProc.running)      return
            if (tdpWriteDebounce.running)  return
            tdpReadProc.running = true
        }
    }

    // ── UI ────────────────────────────────────────────────────────────────────
    Column {
        anchors {
            top:         parent.top
            left:        parent.left
            right:       parent.right
            topMargin:   32
            leftMargin:  20
            rightMargin: 20
        }
        spacing: 0

        // ── Encabezado de batería (solo si hay batería en el sistema) ────────
        Item {
            width:   parent.width
            height:  powerMenu._hasBattery ? batteryCol.implicitHeight : 0
            visible: powerMenu._hasBattery
            clip:    true

            Column {
                id:      batteryCol
                width:   parent.width
                spacing: 0

        // ── Porcentaje + píldora de carga ────────────────────────
        RowLayout {
            width:   parent.width
            spacing: 0

            Text {
                text:           Math.round(BatteryState.percentage) + "%"
                color:          Theme.foreground
                font.family:    Theme.fontFamily
                font.pointSize: 24
                font.bold:      true
            }

            Item { Layout.fillWidth: true }

            // Píldora dinámica con toggle health/bolt
            Item {
                id: pmPill
                width:  54
                height: 26

                property bool _isCharging: BatteryState.state === 1
                property bool _pmShowHealth: false
                property bool _showingHealth: _pmShowHealth || !_isCharging

                Timer {
                    id: pmHealthRevert
                    interval: 3000
                    repeat:   false
                    onTriggered: pmPill._pmShowHealth = false
                }

                ClippingRectangle {
                    anchors.fill: parent
                    radius:       height / 2

                    Rectangle {
                        anchors.fill: parent
                        color: BatteryState.state === 1
                            ? Qt.hsva(Theme.color1.hsvHue,  Theme.color1.hsvSaturation,  Theme.color1.hsvValue  * 0.50, 1)
                            : Qt.hsva(Theme.color15.hsvHue, Theme.color15.hsvSaturation, Theme.color15.hsvValue * 0.40, 1)
                        Behavior on color {
                            enabled: Theme.animationsEnabled
                             ColorAnimation { duration: 400 } }
                    }

                    Rectangle {
                        width:        Math.max(0, Math.min(parent.width, parent.width * (BatteryState.percentage / 100)))
                        height:       parent.height
                        anchors.left: parent.left
                        color:        BatteryState.state === 1 ? Theme.color1 : Theme.color15
                        Behavior on width {
                            enabled: Theme.animationsEnabled
                             NumberAnimation { duration: 600; easing.type: Easing.InOutQuad } }
                        Behavior on color {
                            enabled: Theme.animationsEnabled
                             ColorAnimation { duration: 400 } }
                    }
                }

                // Bolt icon (solo visible cargando y NO mostrando health)
                Image {
                    anchors.centerIn: parent
                    width:            14
                    height:           14
                    source:           Theme.iconsPath + "bolt.svg"
                    opacity:          pmPill._isCharging && !pmPill._pmShowHealth ? 1 : 0
                    visible:          opacity > 0
                    Behavior on opacity {
                        enabled: Theme.animationsEnabled
                         NumberAnimation { duration: 300 } }
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization:      1.0
                        colorizationColor: Qt.hsva(Theme.color15.hsvHue,
                                                   Theme.color15.hsvSaturation,
                                                   Theme.color15.hsvValue, 1)
                    }
                }

                // Health icon + texto
                Row {
                    anchors.centerIn: parent
                    spacing: 2
                    opacity: pmPill._showingHealth && BatteryState.healthPercentage > 0 ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity {
                        enabled: Theme.animationsEnabled
                         NumberAnimation { duration: 300 } }

                    Image {
                        width:      10
                        height:     10
                        sourceSize: Qt.size(10, 10)
                        source:     Theme.iconsPath + "battery_plus.svg"
                        anchors.verticalCenter: parent.verticalCenter
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization:      1.0
                            colorizationColor: Qt.hsva(Theme.color15.hsvHue,
                                                       Theme.color15.hsvSaturation,
                                                       Theme.color15.hsvValue, 1)
                        }
                    }
                    Text {
                        text:  Math.round(BatteryState.healthPercentage) + "%"
                        color: Qt.hsva(Theme.color15.hsvHue,
                                       Theme.color15.hsvSaturation,
                                       Theme.color15.hsvValue, 1)
                        font.family:    Theme.fontFamily
                        font.pointSize: 7
                        font.bold:      true
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                // MouseArea para toggle health (solo cuando cargando)
                MouseArea {
                    anchors.fill: parent
                    cursorShape:  pmPill._isCharging ? Qt.PointingHandCursor : Qt.ArrowCursor
                    enabled:      pmPill._isCharging
                    onClicked: {
                        pmPill._pmShowHealth = true
                        pmHealthRevert.restart()
                    }
                }
            }
        }

        // ── Texto de estado de batería ───────────────────────
        Text {
            width: parent.width
            text: {
                var s = BatteryState.state
                var label = ""
                if (s === 1) {
                    var w = Math.round(BatteryState.changeRate * 10) / 10
                    label = w > 0 ? I18n.t("gameoverlay.power.charging_at", "Cargando a %1W").arg(w) : I18n.t("gameoverlay.power.charging", "Cargando")
                } else if (s === 4) {
                    label = I18n.t("gameoverlay.power.full", "Completa")
                } else {
                    label = I18n.t("gameoverlay.power.discharging", "Descargando")
                }

                var est = BatteryState.estimatedSeconds
                if (est <= 0) return label
                var h = Math.floor(est / 3600)
                var m = Math.floor((est % 3600) / 60)
                var t = ""
                if (h > 0 && m > 0) t = I18n.t("gameoverlay.power.time_hm", "%1 h %2 min").arg(h).arg(m)
                else if (h > 0)     t = I18n.t("gameoverlay.power.time_h", "%1 h").arg(h)
                else                t = I18n.t("gameoverlay.power.time_m", "%1 min").arg(m)

                if (s === 1) return I18n.t("gameoverlay.power.charging_time", "%1 · %2 para completar").arg(label).arg(t)
                return I18n.t("gameoverlay.power.discharging_time", "%1 · %2 restantes").arg(label).arg(t)
            }
            color:          Theme.muted
            font.family:    Theme.fontFamily
            font.pointSize: 10
        }

        Item { height: 10 }

        // Separador visible entre batería y modo de energía
        Rectangle {
            width:  parent.width
            height: 1
            color:  Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.08)
        }

        Item { height: 10 }

            } // Column batteryCol
        } // Item battery wrapper

        // Título
        Text {
            width:          parent.width
            text:           I18n.t("gameoverlay.power.title", "Modo de energía")
            color:          Theme.foreground
            font.family:    Theme.fontFamily
            font.pointSize: 14
            font.weight:    Font.DemiBold
            bottomPadding:  6
        }

        // Subtítulo con governor actual
        Text {
            width:          parent.width
            text:           I18n.t("gameoverlay.power.current", "Actual: %1").arg(powerMenu.currentGovernor)
            color:          Theme.muted
            font.family:    Theme.fontFamily
            font.pointSize: 10
            bottomPadding:  20
        }

        // Lista de modos
        Repeater {
            model: powerMenu.modes
            delegate: Rectangle {
                width:  parent.width
                height: 56
                radius: 10
                color: powerMenu.currentGovernor === modelData.key
                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)
                    : (modeArea.containsMouse
                        ? Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.06)
                        : "transparent")
                // Borde activo (governor aplicado) o foco de teclado (punteado sutil)
                border.color: powerMenu.currentGovernor === modelData.key
                    ? Theme.accent
                    : (powerMenu.inputFocused && powerMenu.keyIndex === index
                        ? Theme.accent
                        : "transparent")
                border.width: (powerMenu.inputFocused && powerMenu.keyIndex === index) ? 2 : 1.5
                Behavior on color {
                    enabled: Theme.animationsEnabled
                     ColorAnimation { duration: 130 } }

                Row {
                    anchors {
                        left:           parent.left
                        verticalCenter: parent.verticalCenter
                        leftMargin:     16
                    }
                    spacing: 14

                    // Ícono del modo
                    Item {
                        width:  22
                        height: 22
                        anchors.verticalCenter: parent.verticalCenter

                        Image {
                            id:         modeIcon
                            anchors.fill: parent
                            source:     Theme.iconsPath + modelData.icon + ".svg"
                            sourceSize: Qt.size(22, 22)
                            smooth:     true
                            visible:    false
                        }
                        MultiEffect {
                            source:            modeIcon
                            anchors.fill:      modeIcon
                            colorization:      1.0
                            colorizationColor: powerMenu.currentGovernor === modelData.key
                                ? Theme.accent : Theme.muted
                            Behavior on colorizationColor {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 130 } }
                        }
                    }

                    // Etiqueta
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text:           modelData.label
                        color:          (powerMenu.currentGovernor === modelData.key || powerMenu.currentGovernor === modelData.legacyKey)
                            ? Theme.accent : Theme.foreground
                        font.family:    Theme.fontFamily
                        font.pointSize: 12
                        font.weight:    Font.Medium
                        Behavior on color {
                            enabled: Theme.animationsEnabled
                             ColorAnimation { duration: 130 } }
                    }
                }

                // Indicador de selección activa (punto derecho)
                Rectangle {
                    visible:                powerMenu.currentGovernor === modelData.key || powerMenu.currentGovernor === modelData.legacyKey
                    anchors {
                        right:          parent.right
                        verticalCenter: parent.verticalCenter
                        rightMargin:    16
                    }
                    width:  8
                    height: 8
                    radius: 4
                    color:  Theme.accent
                }

                MouseArea {
                    id:           modeArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    onClicked: {
                        CpuPowerService.setGovernor(modelData.key)
                    }
                }
            }
        }

        // ── Sección TDP (visible solo si _hasTdp) ────────────────────────────
        Item {
            width:   parent.width
            height:  powerMenu._hasTdp ? tdpCol.implicitHeight : 0
            visible: powerMenu._hasTdp
            clip:    true

            Column {
                id: tdpCol
                width:   parent.width
                spacing: 0

                Item { width: parent.width; height: 20 }

                Text {
                    width:          parent.width
                    text:           I18n.t("gameoverlay.power.tdp_title", "Límite de potencia")
                    color:          Theme.foreground
                    font.family:    Theme.fontFamily
                    font.pointSize: 14
                    font.weight:    Font.DemiBold
                    bottomPadding:  6
                }

                Text {
                    width:          parent.width
                    text:           I18n.t("gameoverlay.power.tdp_status", "STAPM %1W · Slow %2W · Fast %3W").arg(powerMenu.stapmW).arg(powerMenu.slowW).arg(powerMenu.fastW)
                    color:          Theme.muted
                    font.family:    Theme.fontFamily
                    font.pointSize: 10
                    bottomPadding:  14
                }

                // ── Fila 3 presets ───────────────────────────────────────────
                Row {
                    id:      tdpPresetRow
                    width:   parent.width
                    height:  48
                    spacing: 8

                    property color inactiveColor:  Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
                    property color inactiveBorder: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35)
                    property real  btnW: (width - spacing * 2) / 3

                    Repeater {
                        model: ["eco", "bal", "turbo"]
                        delegate: Rectangle {
                            width:  tdpPresetRow.btnW
                            height: tdpPresetRow.height
                            radius: 10

                            readonly property string presetKey: modelData
                            readonly property string presetLabel:
                                presetKey === "eco"   ? I18n.t("gameoverlay.power.tdp_preset_eco", "Eco") :
                                presetKey === "bal"   ? I18n.t("gameoverlay.power.tdp_preset_balanced", "Balanceado") :
                                                        I18n.t("gameoverlay.power.tdp_preset_turbo", "Turbo")
                            readonly property var preset: powerMenu.presetFor(presetKey, powerMenu.maxW)

                            readonly property bool active:
                                powerMenu.tdpProfile === presetKey
                            readonly property bool kbFocused:
                                powerMenu.inputFocused
                                && powerMenu.keyIndex === powerMenu.modes.length + index

                            color: active
                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)
                                : (presetArea.containsMouse
                                    ? Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.06)
                                    : tdpPresetRow.inactiveColor)
                            border.color: kbFocused
                                ? Theme.accent
                                : (active ? Theme.accent : tdpPresetRow.inactiveBorder)
                            border.width: kbFocused ? 2 : 1.5
                            Behavior on color        {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 130 } }
                            Behavior on border.color {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 130 } }

                            // Etiqueta con marquee si overflow (ej. "Balanceado")
                            Item {
                                id:           btnTextClip
                                anchors.fill: parent
                                anchors.leftMargin:  6
                                anchors.rightMargin: 6
                                clip:         true

                                readonly property bool overflows: btnTextA.implicitWidth > btnTextClip.width
                                readonly property real gap:    20
                                readonly property real stride: btnTextA.implicitWidth + gap
                                property real offset: 0

                                SequentialAnimation on offset {
                                    running: btnTextClip.overflows && powerMenu.visible && Theme.animationsEnabled
                                    loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                                    PauseAnimation  { duration: 1500 }
                                    NumberAnimation {
                                        from: 0; to: -btnTextClip.stride
                                        duration:    btnTextClip.stride * 14
                                        easing.type: Easing.Linear
                                    }
                                    PauseAnimation  { duration: 600 }
                                    NumberAnimation { to: 0; duration: 1 }
                                    onRunningChanged: {
                                        if (!running) btnTextClip.offset = 0
                                    }
                                }

                                Text {
                                    id: btnTextA
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: btnTextClip.overflows
                                       ? btnTextClip.offset
                                       : (btnTextClip.width - implicitWidth) / 2
                                    text:           presetLabel
                                    color:          active ? Theme.accent : Theme.foreground
                                    font.family:    Theme.fontFamily
                                    font.pointSize: 11
                                    font.weight:    Font.Medium
                                    Behavior on color {
                                        enabled: Theme.animationsEnabled
                                         ColorAnimation { duration: 130 } }
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    x:       btnTextClip.offset + btnTextClip.stride
                                    visible: btnTextClip.overflows
                                    text:    btnTextA.text
                                    color:   btnTextA.color
                                    font:    btnTextA.font
                                }
                            }

                            MouseArea {
                                id:           presetArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape:  Qt.PointingHandCursor
                                onClicked: powerMenu.applyPreset(
                                    presetKey, preset.stapm, preset.slow, preset.fast)
                            }
                        }
                    }
                }

                Item { width: parent.width; height: 14 }

                // ── Slider custom ────────────────────────────────────────────
                Item {
                    id:      tdpSliderRow
                    width:   parent.width
                    height:  44

                    readonly property bool kbFocused:
                        powerMenu.inputFocused
                        && powerMenu.keyIndex === powerMenu.modes.length + 3

                    Text {
                        id: tdpCustomLabel
                        anchors.left: parent.left
                        anchors.top:  parent.top
                        text:           I18n.t("gameoverlay.power.tdp_custom", "Custom")
                        color:          tdpSliderRow.kbFocused ? Theme.accent : Theme.muted
                        font.family:    Theme.fontFamily
                        font.pointSize: 10
                        Behavior on color {
                            enabled: Theme.animationsEnabled
                             ColorAnimation { duration: 130 } }
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.top:   parent.top
                        text:           powerMenu.stapmW + " W"
                        color:          Theme.foreground
                        font.family:    Theme.fontFamily
                        font.pointSize: 10
                        font.weight:    Font.DemiBold
                    }

                    Item {
                        id: tdpSliderTrack
                        width:  parent.width
                        height: 16
                        anchors.bottom: parent.bottom

                        readonly property real minVal: 5
                        readonly property real range:  Math.max(1, powerMenu.maxW - minVal)
                        readonly property real prog:   Math.max(0, Math.min(1, (powerMenu.stapmW - minVal) / range))

                        // Riel base
                        Rectangle {
                            width: parent.width; height: 6
                            anchors.verticalCenter: parent.verticalCenter
                            radius: 3
                            color: Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.20)
                        }
                        // Riel progreso
                        Rectangle {
                            width:  Math.max(6, tdpSliderTrack.prog * tdpSliderTrack.width)
                            height: 6
                            anchors.verticalCenter: parent.verticalCenter
                            radius: 3
                            color:  Theme.accent
                            Behavior on width {
                                enabled: Theme.animationsEnabled
                                 NumberAnimation { duration: 80 } }
                        }
                        // Thumb
                        Rectangle {
                            id:    tdpThumb
                            width: 6; height: 16; radius: 3
                            anchors.verticalCenter: parent.verticalCenter
                            x:      tdpSliderTrack.prog * tdpSliderTrack.width - 3
                            color:  tdpSliderRow.kbFocused
                                ? (powerMenu.tdpSliderActive ? Theme.color2 : Theme.accent)
                                : Theme.color2
                            scale:  powerMenu.tdpSliderActive ? 1.25 : 1
                            Behavior on x     {
                                enabled: Theme.animationsEnabled
                                 NumberAnimation { duration: 80 } }
                            Behavior on scale {
                                enabled: Theme.animationsEnabled
                                 NumberAnimation { duration: 100 } }
                            Behavior on color {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation  { duration: 120 } }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape:  Qt.SizeHorCursor
                            onPressed: (mouse) => {
                                var p = Math.max(0, Math.min(1, mouse.x / width))
                                var w = Math.round(tdpSliderTrack.minVal + p * tdpSliderTrack.range)
                                powerMenu.setStapmCustom(w)
                            }
                            onPositionChanged: (mouse) => {
                                if (!pressed) return
                                var p = Math.max(0, Math.min(1, mouse.x / width))
                                var w = Math.round(tdpSliderTrack.minVal + p * tdpSliderTrack.range)
                                powerMenu.setStapmCustom(w)
                            }
                        }
                    }
                }

                Item { width: parent.width; height: 4 }
            }
        }

        // ── Separador + sección Bluetooth ──────────────────────────────────
        Item { width: parent.width; height: 16 }

        Rectangle {
            width:  parent.width
            height: 1
            color:  Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.12)
        }

        Item { width: parent.width; height: 12 }

        Text {
            width:               parent.width
            text:                I18n.t("gameoverlay.power.other_devices", "Otros dispositivos")
            color:               Theme.muted
            font.family:         Theme.fontFamily
            font.pointSize:      10
            font.capitalization: Font.AllUppercase
            font.letterSpacing:  0.8
            bottomPadding:       6
        }

        Text {
            visible:        powerMenu.btDevices.length === 0
            width:          parent.width
            text:           I18n.t("gameoverlay.power.no_bt_devices", "Sin dispositivos conectados con batería")
            color:          Qt.rgba(Theme.muted.r, Theme.muted.g, Theme.muted.b, 0.6)
            font.family:    Theme.fontFamily
            font.pointSize: 10
            bottomPadding:  8
        }

        Repeater {
            model: powerMenu.btDevices
            delegate: Column {
                width:   parent.width
                spacing: 0

                // ── Fila principal ────────────────────────────────────────
                Rectangle {
                    id:     btRow
                    width:  parent.width
                    height: 56
                    radius: 10

                    property bool kbSelected: powerMenu.inputFocused
                        && powerMenu.keyIndex === powerMenu.btKeyOffset + index
                    property bool expanded:   powerMenu.expandedMac === modelData.mac

                    // ── Animación de flecha (igual que el tray icon) ──────────────────
                    property real arrowAngle: 0
                    property bool _chevReady: false
                    Component.onCompleted: _chevReady = true
                    onExpandedChanged: {
                        if (!_chevReady) return
                        if (expanded) {
                            chevCloseAnim.stop()
                            arrowAngle = 0
                            chevOpenAnim.start()
                        } else {
                            chevOpenAnim.stop()
                            arrowAngle = 180
                            chevCloseAnim.start()
                        }
                    }
                    NumberAnimation {
                        id:          chevOpenAnim
                        target:      btRow
                        property:    "arrowAngle"
                        from:        0; to: 180
                        duration:    220
                        easing.type: Easing.InOutQuad
                    }
                    NumberAnimation {
                        id:          chevCloseAnim
                        target:      btRow
                        property:    "arrowAngle"
                        from:        180; to: 360
                        duration:    220
                        easing.type: Easing.InOutQuad
                        onFinished:  btRow.arrowAngle = 0
                    }

                    color: expanded || kbSelected
                        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
                        : (btRowArea.containsMouse
                            ? Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.06)
                            : "transparent")
                    border.color: kbSelected ? Theme.accent : "transparent"
                    border.width: 1.5
                    Behavior on color {
                        enabled: Theme.animationsEnabled
                         ColorAnimation { duration: 130 } }

                    Row {
                        anchors {
                            left:           parent.left
                            verticalCenter: parent.verticalCenter
                            leftMargin:     16
                        }
                        spacing: 14

                        // Ícono de dispositivo
                        Item {
                            width:  22
                            height: 22
                            anchors.verticalCenter: parent.verticalCenter

                            Image {
                                id:           btDevIcon
                                anchors.fill: parent
                                source:       powerMenu.deviceIcon(modelData.name)
                                sourceSize:   Qt.size(22, 22)
                                smooth:       true
                                visible:      false
                            }
                            MultiEffect {
                                source:            btDevIcon
                                anchors.fill:      btDevIcon
                                colorization:      1.0
                                colorizationColor: Theme.accent
                            }
                        }

                        // Nombre + batería
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            // Nombre con marquee si es muy largo
                            Item {
                                id:      nameClip
                                width:   160
                                height:  btNameText.implicitHeight
                                clip:    true

                                Text {
                                    id:             btNameText
                                    text:           modelData.name
                                    color:          Theme.foreground
                                    font.family:    Theme.fontFamily
                                    font.pointSize: 12
                                    font.weight:    Font.Medium

                                    // Marquee: solo si el texto supera el contenedor
                                    property bool needsScroll: implicitWidth > nameClip.width
                                    x: 0

                                    SequentialAnimation on x {
                                        running:  btNameText.needsScroll && powerMenu.visible && Theme.animationsEnabled
                                        loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                                        PauseAnimation   { duration: 1200 }
                                        NumberAnimation  {
                                            to:          -(btNameText.implicitWidth - nameClip.width + 8)
                                            duration:    btNameText.implicitWidth * 20
                                            easing.type: Easing.Linear
                                        }
                                        PauseAnimation   { duration: 600 }
                                        NumberAnimation  { to: 0; duration: 300 }
                                        onRunningChanged: {
                                            if (!running) btNameText.x = 0
                                        }
                                    }
                                }
                            }

                            Text {
                                text:           I18n.t("gameoverlay.power.battery_status", "Batería: %1%").arg(modelData.battery)
                                color:          Theme.muted
                                font.family:    Theme.fontFamily
                                font.pointSize: 9
                            }
                        }
                    }

                    // Chevron derecho
                    Item {
                        width:  18
                        height: 18
                        anchors {
                            right:          parent.right
                            verticalCenter: parent.verticalCenter
                            rightMargin:    16
                        }

                        Image {
                            id:           chevronImg
                            anchors.fill: parent
                            source:       Theme.iconsPath + "chevron-down.svg"
                            sourceSize:   Qt.size(18, 18)
                            smooth:       true
                            visible:      false
                            rotation:     btRow.arrowAngle
                        }
                        MultiEffect {
                            source:            chevronImg
                            anchors.fill:      chevronImg
                            colorization:      1.0
                            colorizationColor: Theme.muted
                        }
                    }

                    MouseArea {
                        id:           btRowArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape:  Qt.PointingHandCursor
                        onClicked: {
                            powerMenu.expandedMac =
                                (powerMenu.expandedMac === modelData.mac) ? "" : modelData.mac
                        }
                    }
                }

                // ── Panel desplegable: desconectar ────────────────────────
                Item {
                    width:  parent.width
                    height: powerMenu.expandedMac === modelData.mac ? 46 : 0
                    clip:   true
                    Behavior on height {
                        enabled: Theme.animationsEnabled
                         NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                    Rectangle {
                        id: disconnRect
                        anchors {
                            left:         parent.left
                            right:        parent.right
                            bottom:       parent.bottom
                            leftMargin:   8
                            rightMargin:  8
                            bottomMargin: 4
                        }
                        height: 36
                        radius: 8
                        property bool kbOnDisconn: powerMenu.inputFocused
                            && powerMenu.disconnectFocused
                            && powerMenu.expandedMac === modelData.mac
                        color: disconnArea.containsMouse || kbOnDisconn
                            ? Qt.rgba(Theme.warning.r, Theme.warning.g, Theme.warning.b, 0.18)
                            : Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.06)
                        border.color: kbOnDisconn ? Theme.accent : "transparent"
                        border.width: 1.5
                        Behavior on color {
                            enabled: Theme.animationsEnabled
                             ColorAnimation { duration: 120 } }

                        Row {
                            anchors.centerIn: parent
                            spacing: 8

                            Item {
                                width:  16; height: 16
                                anchors.verticalCenter: parent.verticalCenter

                                Image {
                                    id:           disconnIcon
                                    anchors.fill: parent
                                    source:       Theme.iconsPath + "bluetooth-off.svg"
                                    sourceSize:   Qt.size(16, 16)
                                    smooth:       true
                                    visible:      false
                                }
                                MultiEffect {
                                    source:            disconnIcon
                                    anchors.fill:      disconnIcon
                                    colorization:      1.0
                                    colorizationColor: (disconnArea.containsMouse || disconnRect.kbOnDisconn) ? Theme.warning : Theme.muted
                                    Behavior on colorizationColor {
                                        enabled: Theme.animationsEnabled
                                         ColorAnimation { duration: 120 } }
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text:           I18n.t("gameoverlay.power.disconnect", "Desconectar")
                                color:          (disconnArea.containsMouse || disconnRect.kbOnDisconn) ? Theme.warning : Theme.muted
                                font.family:    Theme.fontFamily
                                font.pointSize: 11
                                font.weight:    Font.Medium
                                Behavior on color {
                                    enabled: Theme.animationsEnabled
                                     ColorAnimation { duration: 120 } }
                            }
                        }

                        MouseArea {
                            id:           disconnArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape:  Qt.PointingHandCursor
                            onClicked: {
                                powerMenu.expandedMac = ""
                                powerMenu.btDisconnect(modelData.mac)
                            }
                        }
                    }
                }
            }
        }

        Item { width: parent.width; height: 8 }
    }

    // ── Hint slider TDP (mismo patrón que MultimediaMenu) ────────────────────
    Rectangle {
        id: tdpSliderHint
        visible: powerMenu.inputFocused
            && powerMenu._hasTdp
            && powerMenu.keyIndex === powerMenu.modes.length + 3
        anchors {
            bottom:           parent.bottom
            horizontalCenter: parent.horizontalCenter
            bottomMargin:     8
        }
        width:  parent.width - 24
        height: 24
        radius: 6
        color:  Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.06)

        Text {
            anchors.centerIn: parent
            text: powerMenu.tdpSliderActive
                ? I18n.t("gameoverlay.power.tdp_slider_hint_active", "←→ ±1W · ↵ aplicar")
                : I18n.t("gameoverlay.common.adjust_hint", "↵ ajustar con ←→")
            color:          Theme.muted
            font.family:    Theme.fontFamily
            font.pointSize: 9
        }
    }

    Component.onDestruction: {
        btPollTimer.stop()
        tdpPollTimer.stop()
        if (btListProc.running)   btListProc.running   = false
        if (tdpReadProc.running)  tdpReadProc.running  = false
        if (tdpWriteProc.running) tdpWriteProc.running = false
        if (govCheckProc.running) govCheckProc.running = false
        if (eppCheckProc.running) eppCheckProc.running = false
        if (gpuCheckProc.running) gpuCheckProc.running = false
    }
}
