import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Bluetooth
import CripertoShell 1.0

Item {
    id: settingsMenu

    readonly property string menuIcon:  "settings"
    readonly property string menuLabel: I18n.t("gameoverlay.settings.menu_label", "Configuración")

    // Estado (bindings reactivos + backend)
    property bool wifiEnabled:        Networking.wifiEnabled
    property bool btEnabled:          BluetoothState.enabled || (Bluetooth.defaultAdapter ? Bluetooth.defaultAdapter.enabled : false)
    property bool blueLightEnabled:   false
    property string overlaySide:      "left"
    // Ruta del side.conf — inyectada por GameOverlay via Binding
    property string sideFilePath:     ""
    signal sideChangeRequested(string newSide)  // solo para UI local
    signal overlayCloseRequested()              // pide al overlay que se cierre

    // Temperatura del filtro leída del .conf
    property int _sunsetFilterTemp: 3500

    // Rutas de hyprsunset (el overlay corre en proceso separado)
    readonly property string _hyprDir:    (Quickshell.env("HOME") || "") + "/.config/hypr"
    readonly property string _sunsetConf: _hyprDir + "/hyprsunset.conf"

    // Foco teclado
    property int  keyIndex:     0
    property bool inputFocused: true

    readonly property int toggleCount: 5

    // Colores del tema
    readonly property color rowBg:          "transparent"
    readonly property color rowBgHover:     Qt.rgba(Theme.color0.r, Theme.color0.g, Theme.color0.b, 0.30)
    readonly property color rowBgFocus:     Qt.rgba(Theme.color0.r, Theme.color0.g, Theme.color0.b, 0.50)
    readonly property color rowBorder:      Qt.rgba(Theme.color1.r, Theme.color1.g, Theme.color1.b, 0.50)
    readonly property color rowBorderFocus: Qt.rgba(Theme.color1.r, Theme.color1.g, Theme.color1.b, 0.80)
    readonly property color toggleOn:       Qt.rgba(Theme.color1.r, Theme.color1.g, Theme.color1.b, 1.0)
    readonly property color toggleOff:      Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.22)
    readonly property color iconOn:         Qt.rgba(Theme.color1.r, Theme.color1.g, Theme.color1.b, 1.0)
    readonly property color iconOff:        Theme.tint(Theme.text, 0.65)

    // Backend: Filtro de luz azul (hyprsunset)
    // Lee el hyprsunset.conf generado por DisplaysState para sincronizar el estado.
    // Perfil con temperature = N → filtro ON. identity = true → filtro OFF.
    FileView {
        id: sunsetConfFile
        path: settingsMenu._sunsetConf
        watchChanges: true
        preload: true
        printErrors: false
        onLoaded:      settingsMenu._parseSunsetConf(text())
        onFileChanged: reload()
    }

    function _parseSunsetConf(txt) {
        var lines      = (txt || "").split("\n")
        var filterTemp = 3500
        var hasIdent   = false
        var hasTemp    = false
        for (var i = 0; i < lines.length; i++) {
            var raw = lines[i]
            var ft  = raw.match(/^#\s*qs-filter-temp:\s*(\d+)/)
            if (ft) { filterTemp = parseInt(ft[1]) || 3500; continue }
            var stripped = raw.replace(/#.*$/, "").trim()
            if (stripped === "identity = true") hasIdent = true
            if (stripped.startsWith("temperature"))  hasTemp  = true
        }
        settingsMenu._sunsetFilterTemp  = filterTemp
        settingsMenu.blueLightEnabled   = hasTemp && !hasIdent
    }

    // Toggle via hyprctl hyprsunset IPC con auto-recovery seguro (sin carreras de socket)
    Process {
        id: sunsetApplyProc
        property var targetArgs: ["identity"]
        running: false
        onExited: (code, status) => {
            if (code === 0) return
            sunsetRecoverProc.targetArgs = sunsetApplyProc.targetArgs
            if (sunsetRecoverProc.running) return
            sunsetRecoverProc.command = [
                "/bin/bash", "-c",
                "exec {fd}<> <(:); " +
                "pkill -x hyprsunset >/dev/null 2>&1 || true; " +
                "i=0; while pgrep -x hyprsunset >/dev/null 2>&1; do " +
                "  i=$((i + 1)); " +
                "  if [ \"$i\" -ge 20 ]; then pkill -9 -x hyprsunset >/dev/null 2>&1 || true; read -t 0.05 -u \"$fd\" || true; break; fi; " +
                "  read -t 0.05 -u \"$fd\" || true; " +
                "done; " +
                "SOCK_DIR=\"${XDG_RUNTIME_DIR:-/tmp}/hypr/${HYPRLAND_INSTANCE_SIGNATURE:-}\"; " +
                "if [ -n \"${HYPRLAND_INSTANCE_SIGNATURE:-}\" ] && ! pgrep -x hyprsunset >/dev/null 2>&1; then rm -f \"$SOCK_DIR/.hyprsunset.sock\"; fi; " +
                "nohup hyprsunset >/dev/null 2>&1 </dev/null & " +
                "j=0; while [ \"$j\" -lt 40 ]; do " +
                "  if hyprctl hyprsunset gamma >/dev/null 2>&1; then break; fi; " +
                "  j=$((j + 1)); read -t 0.05 -u \"$fd\" || true; " +
                "done"
            ]
            sunsetRecoverProc.running = true
        }
    }

    Process {
        id: sunsetRecoverProc
        property var targetArgs: ["identity"]
        running: false
        onExited: (code, status) => {
            if (code === 0)
                Quickshell.execDetached(["hyprctl", "hyprsunset"].concat(sunsetRecoverProc.targetArgs))
        }
    }



    // Navegación por teclado
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Down) {
            keyIndex = (keyIndex + 1) % toggleCount
            event.accepted = true
        } else if (event.key === Qt.Key_Up) {
            keyIndex = (keyIndex + toggleCount - 1) % toggleCount
            event.accepted = true
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Space) {
            switch (keyIndex) {
                case 0: Networking.wifiEnabled = !Networking.wifiEnabled; break
                case 1: BluetoothState.togglePower(); break
                case 2: _toggleBlueLight(); break
                case 3: _toggleSide(); break
                case 4:
                    if (!GamemodeService.isLocked)
                        GamemodeService.setGamemodeManual(!GamemodeService.gamemodeManual)
                    break
            }
            event.accepted = true
        }
    }

    function _toggleBlueLight() {
        var newVal = !settingsMenu.blueLightEnabled
        settingsMenu.blueLightEnabled = newVal
        var args = newVal ? ["temperature", String(settingsMenu._sunsetFilterTemp)] : ["identity"]
        sunsetApplyProc.targetArgs = args
        sunsetApplyProc.command = ["hyprctl", "hyprsunset"].concat(args)
        sunsetApplyProc.running = false
        sunsetApplyProc.running = true
    }

    // Escribe side.conf con el nuevo lado.
    // El comando se asigna imperativamente desde _writeSide() para evitar
    // race conditions del binding declarativo (el valor podía quedar
    // desfasado al re-evaluarse antes de running=true).
    Process {
        id: writeSideProc
        running: false
    }

    function _writeSide(side) {
        var cmd = "FILE='" + settingsMenu.sideFilePath + "'; " +
            "mkdir -p \"$(dirname \"$FILE\")\"; " +
            "if [ -f \"$FILE\" ]; then " +
            "  sed -i 's/^side[[:space:]]*=.*/side = " + side + "/' \"$FILE\"; " +
            "else " +
            "  printf '# Game Overlay config\\nside = " + side + "\\n' > \"$FILE\"; " +
            "fi"
        writeSideProc.command = ["bash", "-c", cmd]
        writeSideProc.running = true
    }

    function _toggleSide() {
        if (!settingsMenu.sideFilePath) return
        var newSide = settingsMenu.overlaySide === "left" ? "right" : "left"
        settingsMenu.overlaySide = newSide
        // 1. Persiste el cambio en side.conf
        settingsMenu._writeSide(newSide)
        // 2. Señal local (para UI reactiva)
        settingsMenu.sideChangeRequested(newSide)
        // 3. Cierra el overlay — al reabrirse el FileView habrá detectado el cambio
        settingsMenu.overlayCloseRequested()
    }

    // Componente reutilizable: fila de toggle
    component SettingsRow: Rectangle {
        id: rowRoot

        property int    rowIndex:   0
        property bool   isOn:       false
        property string iconSource: ""
        property string labelText:  ""

        signal toggled()

        width: parent.width
        height: 54
        radius: 10

        color: (settingsMenu.inputFocused && settingsMenu.keyIndex === rowIndex)
            ? settingsMenu.rowBgFocus
            : (hoverArea.containsMouse ? settingsMenu.rowBgHover : settingsMenu.rowBg)

        border.color: (settingsMenu.inputFocused && settingsMenu.keyIndex === rowIndex)
            ? settingsMenu.rowBorderFocus
            : settingsMenu.rowBorder
        border.width: 1

        Behavior on color        {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
             ColorAnimation { duration: 160 } }
        Behavior on border.color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
             ColorAnimation { duration: 160 } }

        // Ícono
        Item {
            id: iconSlot
            width: 20; height: 20
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left; anchors.leftMargin: 14

            Image {
                id: iconImg
                anchors.fill: parent
                source: rowRoot.iconSource
                sourceSize: Qt.size(20, 20); smooth: true
                visible: false
            }
            MultiEffect {
                source: iconImg; anchors.fill: parent
                colorization: 1.0
                colorizationColor: rowRoot.isOn ? settingsMenu.iconOn : settingsMenu.iconOff
                Behavior on colorizationColor {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 200 } }
            }
        }

        // Label
        Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: iconSlot.right; anchors.leftMargin: 11
            text: rowRoot.labelText
            color: rowRoot.isOn
                ? Qt.rgba(Theme.color15.r, Theme.color15.g, Theme.color15.b, 0.92)
                : Theme.tint(Theme.text, 0.72)
            font.family: Theme.fontFamily
            font.pixelSize: Math.round(15 * Theme.fontSizeScale)
            font.weight: rowRoot.isOn ? Font.Medium : Font.Normal
            Behavior on color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                 ColorAnimation { duration: 200 } }
        }

        // Toggle switch
        Item {
            id: toggleSlot
            width: 40; height: 20
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right; anchors.rightMargin: 14

            Rectangle {
                anchors.fill: parent
                radius: 4
                color: rowRoot.isOn ? settingsMenu.toggleOn : settingsMenu.toggleOff
                Behavior on color {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 200 } }
            }
            Rectangle {
                width: 14; height: 14; radius: 3
                anchors.verticalCenter: parent.verticalCenter
                x: rowRoot.isOn ? 23 : 3
                color: Theme.text
                Behavior on x {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                     NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            }
        }

        // Hover / click
        MouseArea {
            id: hoverArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: settingsMenu.keyIndex = rowRoot.rowIndex
            onClicked: { settingsMenu.keyIndex = rowRoot.rowIndex; rowRoot.toggled() }
        }
    }

    // UI
    Column {
        anchors {
            top: parent.top; left: parent.left; right: parent.right
            topMargin: 28; leftMargin: 16; rightMargin: 16
        }
        spacing: 0

        Text {
            width: parent.width
            text: I18n.t("gameoverlay.settings.title", "Configuración")
            color: Qt.rgba(Theme.color15.r, Theme.color15.g, Theme.color15.b, 0.92)
            font.family: Theme.fontFamily
            font.pixelSize: Math.round(17 * Theme.fontSizeScale)
            font.weight: Font.Medium
        }

        Item { width: parent.width; height: 3 }

        Text {
            width: parent.width
            text: I18n.t("gameoverlay.settings.subtitle", "Ajustes rápidos")
            color: Theme.muted
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSubheading
            font.weight: Font.Normal
        }

        Item { width: parent.width; height: 18 }

        // WiFi
        SettingsRow {
            rowIndex:   0
            isOn:       settingsMenu.wifiEnabled
            iconSource: Theme.iconsPath + (wifiEnabled ? "wifi-3.svg" : "wifi-off.svg")
            labelText:  I18n.t("gameoverlay.settings.wifi_label", "WiFi")
            onToggled:  Networking.wifiEnabled = !Networking.wifiEnabled
        }

        Item { width: parent.width; height: 9 }

        // Bluetooth
        SettingsRow {
            rowIndex:   1
            isOn:       settingsMenu.btEnabled
            iconSource: Theme.iconsPath + (btEnabled ? "bluetooth-connected.svg" : "bluetooth-off.svg")
            labelText:  I18n.t("gameoverlay.settings.bluetooth_label", "Bluetooth")
            opacity:    (BluetoothState.available || Bluetooth.defaultAdapter) ? 1.0 : 0.4
            enabled:    (BluetoothState.available || Bluetooth.defaultAdapter !== null)
            onToggled:  {
                BluetoothState.togglePower()
            }
        }

        Item { width: parent.width; height: 9 }

        // Blue light filter
        SettingsRow {
            rowIndex:   2
            isOn:       settingsMenu.blueLightEnabled
            iconSource: Theme.iconsPath + "lightbulb.svg"
            labelText:  I18n.t("gameoverlay.settings.blue_light_label", "Filtro de luz azul")
            onToggled:  settingsMenu._toggleBlueLight()
        }

        Item { width: parent.width; height: 9 }

        // Side position
        SettingsRow {
            rowIndex:   3
            isOn:       settingsMenu.overlaySide === "right"
            iconSource: Theme.iconsPath + (overlaySide === "left" ? "chevron-left.svg" : "chevron-right.svg")
            labelText:  overlaySide === "left"
                ? I18n.t("gameoverlay.settings.side_left_label",  "Posición: Izquierda")
                : I18n.t("gameoverlay.settings.side_right_label", "Posición: Derecha")
            onToggled:  settingsMenu._toggleSide()
        }

        Item { width: parent.width; height: 9 }

        // Gamemode
        SettingsRow {
            rowIndex:   4
            isOn:       GamemodeService.gamemodeActive
            iconSource: Theme.iconsPath + "rocket-launch.svg"
            labelText:  I18n.t("gameoverlay.settings.gamemode_label", "Modo Rendimiento")
            opacity:    GamemodeService.isLocked ? 0.5 : 1.0
            enabled:    !GamemodeService.isLocked
            onToggled: if (!GamemodeService.isLocked) GamemodeService.setGamemodeManual(!GamemodeService.gamemodeManual)
        }
    }

    Component.onDestruction: {
        if (sunsetApplyProc.running)   sunsetApplyProc.running   = false
        if (sunsetRecoverProc.running) sunsetRecoverProc.running = false
        if (writeSideProc.running)     writeSideProc.running     = false
    }
}
