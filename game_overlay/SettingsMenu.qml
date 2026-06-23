import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Bluetooth
import quickshell 1.0

Item {
    id: settingsMenu

    readonly property string menuIcon:  "settings"
    readonly property string menuLabel: I18n.t("gameoverlay.settings.menu_label", "Configuración")

    // ── Estado (bindings reactivos + backend) ────
    property bool wifiEnabled:        Networking.wifiEnabled
    property bool btEnabled:          Bluetooth.defaultAdapter ? Bluetooth.defaultAdapter.enabled : false
    property bool blueLightEnabled:   false
    property bool blurEnabled:        false
    property bool animationsEnabled:  false
    property string overlaySide:      "left"
    signal sideChangeRequested(string newSide)

    // ── Detectores de estado al cargar ────
    Process {
        id: checkSunsetProc
        running: true
        command: ["bash", "-c", "pgrep -x hyprsunset > /dev/null && echo ON || echo OFF"]
        stdout: SplitParser {
            onRead: line => {
                settingsMenu.blueLightEnabled = line.trim() === "ON"
            }
        }
    }

    Process {
        id: checkBlurProc
        running: true
        command: [
            "bash", "-c",
            "hyprctl getoption decoration:blur:enabled -j | python3 -c 'import sys,json; print(\"ON\" if json.load(sys.stdin)[\"int\"] else \"OFF\")'"
        ]
        stdout: SplitParser {
            onRead: line => {
                settingsMenu.blurEnabled = line.trim() === "ON"
            }
        }
    }

    Process {
        id: checkAnimProc
        running: true
        command: [
            "bash", "-c",
            "hyprctl getoption animations:enabled -j | python3 -c 'import sys,json; print(\"ON\" if json.load(sys.stdin)[\"int\"] else \"OFF\")'"
        ]
        stdout: SplitParser {
            onRead: line => {
                settingsMenu.animationsEnabled = line.trim() === "ON"
            }
        }
    }

    // ── Toggles via Process ────
    Process {
        id: sunsetToggleProc
        running: false
        property bool targetOn: false
        command: targetOn
            ? ["bash", "-c", "hyprsunset -t 4500 &"]
            : ["bash", "-c", "pkill -x hyprsunset; true"]
    }

    Process {
        id: blurToggleProc
        running: false
        property bool targetOn: false
        command: [
            "bash", "-c",
            "hyprctl keyword decoration:blur:enabled " + (targetOn ? "true" : "false")
        ]
    }

    Process {
        id: animToggleProc
        running: false
        property bool targetOn: false
        command: [
            "bash", "-c",
            "hyprctl keyword animations:enabled " + (targetOn ? "true" : "false")
        ]
    }

    // ── Foco teclado ────
    property int  keyIndex:     0
    property bool inputFocused: true

    readonly property int toggleCount: 6

    // ── Colores del tema ────
    // Fondo de ítem: transparente (hereda el fondo del panel)
    readonly property color rowBg:          "transparent"
    readonly property color rowBgHover:     Qt.rgba(Theme.color0.r, Theme.color0.g, Theme.color0.b, 0.30)
    readonly property color rowBgFocus:     Qt.rgba(Theme.color0.r, Theme.color0.g, Theme.color0.b, 0.50)
    // Borde: color1 (accent) al 50% / 80%
    readonly property color rowBorder:      Qt.rgba(Theme.color1.r, Theme.color1.g, Theme.color1.b, 0.50)
    readonly property color rowBorderFocus: Qt.rgba(Theme.color1.r, Theme.color1.g, Theme.color1.b, 0.80)
    // Toggle on: color1 (accent) / off: color8 tenue
    readonly property color toggleOn:       Qt.rgba(Theme.color1.r, Theme.color1.g, Theme.color1.b, 1.0)
    readonly property color toggleOff:      Qt.rgba(Theme.color8.r, Theme.color8.g, Theme.color8.b, 0.35)
    // Ícono on: color1 (accent) / off: color8 (gris)
    readonly property color iconOn:         Qt.rgba(Theme.color1.r, Theme.color1.g, Theme.color1.b, 1.0)
    readonly property color iconOff:        Qt.rgba(Theme.color8.r, Theme.color8.g, Theme.color8.b, 0.55)

    // ── Navegación por teclado ────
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
                case 1: if (Bluetooth.defaultAdapter) Bluetooth.defaultAdapter.enabled = !Bluetooth.defaultAdapter.enabled; break
                case 2: sunsetToggleProc.targetOn = !settingsMenu.blueLightEnabled; sunsetToggleProc.running = true; settingsMenu.blueLightEnabled = !settingsMenu.blueLightEnabled; break
                case 3: blurToggleProc.targetOn = !settingsMenu.blurEnabled; blurToggleProc.running = true; settingsMenu.blurEnabled = !settingsMenu.blurEnabled; break
                case 4: animToggleProc.targetOn = !settingsMenu.animationsEnabled; animToggleProc.running = true; settingsMenu.animationsEnabled = !settingsMenu.animationsEnabled; break
                case 5: var newSide = overlaySide === "left" ? "right" : "left"; overlaySide = newSide; sideChangeRequested(newSide); break
            }
            event.accepted = true
        }
    }

    // ── Componente reutilizable: fila de toggle ────
    component SettingsRow: Rectangle {
        id: rowRoot

        property int   rowIndex:    0
        property bool  isOn:        false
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

        Behavior on color       { ColorAnimation { duration: 160 } }
        Behavior on border.color{ ColorAnimation { duration: 160 } }

        // ── Ícono ──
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
                colorizationColor: rowRoot.isOn
                    ? settingsMenu.iconOn
                    : settingsMenu.iconOff
                Behavior on colorizationColor { ColorAnimation { duration: 200 } }
            }
        }

        // ── Label ──
        Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: iconSlot.right; anchors.leftMargin: 11
            text: rowRoot.labelText
            color: rowRoot.isOn
                ? Qt.rgba(Theme.color15.r, Theme.color15.g, Theme.color15.b, 0.92)
                : Qt.rgba(Theme.color8.r,  Theme.color8.g,  Theme.color8.b,  0.80)
            font.family: Theme.fontFamily
            font.pointSize: 11
            font.weight: rowRoot.isOn ? Font.Medium : Font.Normal
            Behavior on color { ColorAnimation { duration: 200 } }
        }

        // ── Toggle switch (rectangular) ──
        Item {
            id: toggleSlot
            width: 40; height: 20
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right; anchors.rightMargin: 14

            Rectangle {
                id: toggleTrack
                anchors.fill: parent
                radius: 4
                color: rowRoot.isOn ? settingsMenu.toggleOn : settingsMenu.toggleOff
                Behavior on color { ColorAnimation { duration: 200 } }
            }
            Rectangle {
                id: toggleThumb
                width: 14; height: 14; radius: 3
                anchors.verticalCenter: parent.verticalCenter
                x: rowRoot.isOn ? 23 : 3
                color: Theme.text
                Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            }
        }

        // ── Hover / click ──
        MouseArea {
            id: hoverArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: settingsMenu.keyIndex = rowRoot.rowIndex
            onClicked: { settingsMenu.keyIndex = rowRoot.rowIndex; rowRoot.toggled() }
        }
    }

    // ── UI ────
    Column {
        anchors {
            top: parent.top; left: parent.left; right: parent.right
            topMargin: 28; leftMargin: 16; rightMargin: 16
        }
        spacing: 0

        // ── Header ────
        Text {
            width: parent.width
            text: I18n.t("gameoverlay.settings.title", "Configuración")
            color: Qt.rgba(Theme.color15.r, Theme.color15.g, Theme.color15.b, 0.92)
            font.family: Theme.fontFamily
            font.pointSize: 13
            font.weight: Font.Medium
        }

        Item { width: parent.width; height: 3 }

        Text {
            width: parent.width
            text: I18n.t("gameoverlay.settings.subtitle", "Ajustes rápidos")
            color: Qt.rgba(Theme.color8.r, Theme.color8.g, Theme.color8.b, 0.80)
            font.family: Theme.fontFamily
            font.pointSize: 9.5
            font.weight: Font.Normal
        }

        Item { width: parent.width; height: 18 }

        // ── WiFi ────
        SettingsRow {
            rowIndex:   0
            isOn:       settingsMenu.wifiEnabled
            iconSource: Theme.iconsPath + (wifiEnabled ? "wifi-3.svg" : "wifi-off.svg")
            labelText:  I18n.t("gameoverlay.settings.wifi_label", "WiFi")
            onToggled:  Networking.wifiEnabled = !Networking.wifiEnabled
        }

        Item { width: parent.width; height: 9 }

        // ── Bluetooth ────
        SettingsRow {
            rowIndex:   1
            isOn:       settingsMenu.btEnabled
            iconSource: Theme.iconsPath + (btEnabled ? "bluetooth-connected.svg" : "bluetooth-off.svg")
            labelText:  I18n.t("gameoverlay.settings.bluetooth_label", "Bluetooth")
            opacity:    Bluetooth.defaultAdapter ? 1.0 : 0.4
            enabled:    Bluetooth.defaultAdapter !== null
            onToggled:  {
                if (Bluetooth.defaultAdapter)
                    Bluetooth.defaultAdapter.enabled = !Bluetooth.defaultAdapter.enabled
            }
        }

        Item { width: parent.width; height: 9 }

        // ── Blue light filter ────
        SettingsRow {
            rowIndex:   2
            isOn:       settingsMenu.blueLightEnabled
            iconSource: Theme.iconsPath + "lightbulb.svg"
            labelText:  I18n.t("gameoverlay.settings.blue_light_label", "Filtro de luz azul")
            onToggled:  {
                sunsetToggleProc.targetOn = !settingsMenu.blueLightEnabled
                sunsetToggleProc.running = true
                settingsMenu.blueLightEnabled = !settingsMenu.blueLightEnabled
            }
        }

        Item { width: parent.width; height: 9 }

        // ── Blur ────
        SettingsRow {
            rowIndex:   3
            isOn:       settingsMenu.blurEnabled
            iconSource: Theme.iconsPath + "monitor.svg"
            labelText:  I18n.t("gameoverlay.settings.blur_label", "Blur")
            onToggled:  {
                blurToggleProc.targetOn = !settingsMenu.blurEnabled
                blurToggleProc.running = true
                settingsMenu.blurEnabled = !settingsMenu.blurEnabled
            }
        }

        Item { width: parent.width; height: 9 }

        // ── Animations ────
        SettingsRow {
            rowIndex:   4
            isOn:       settingsMenu.animationsEnabled
            iconSource: Theme.iconsPath + "rocket-launch.svg"
            labelText:  I18n.t("gameoverlay.settings.animations_label", "Animaciones")
            onToggled:  {
                animToggleProc.targetOn = !settingsMenu.animationsEnabled
                animToggleProc.running = true
                settingsMenu.animationsEnabled = !settingsMenu.animationsEnabled
            }
        }

        Item { width: parent.width; height: 9 }

        // ── Side position ────
        SettingsRow {
            rowIndex:   5
            isOn:       settingsMenu.overlaySide === "right"
            iconSource: Theme.iconsPath + (overlaySide === "left" ? "chevron-left.svg" : "chevron-right.svg")
            labelText:  overlaySide === "left"
                ? I18n.t("gameoverlay.settings.side_left_label",  "Posición: Izquierda")
                : I18n.t("gameoverlay.settings.side_right_label", "Posición: Derecha")
            onToggled:  {
                var newSide = settingsMenu.overlaySide === "left" ? "right" : "left"
                settingsMenu.overlaySide = newSide
                settingsMenu.sideChangeRequested(newSide)
            }
        }
    }
}
