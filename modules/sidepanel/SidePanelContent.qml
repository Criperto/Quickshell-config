// ─────────────────────────────────────────────────────────────────────────────
// SidePanelContent.qml — Componente ensamblador principal del Side Panel
// ─────────────────────────────────────────────────────────────────────────────

import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import "components"
import "submenus"
import "../.."

Item {
    id: panelRoot

    signal closeRequested()

    // ─────────────────────────────────────────────────────────────────────────
    // ESTADO LOCAL DE ACCESOS RÁPIDOS Y SUBMENÚS
    // ─────────────────────────────────────────────────────────────────────────
    property var wifiButtonGeom: ({ x: 16, y: 80, width: 120, height: 48 })
    property bool wifiMenuOpen: false

    // Estado Bluetooth
    property bool btEnabled: false
    Process {
        id: btProc
        command: ["/bin/sh", "-c", "bluetoothctl show 2>/dev/null | grep -i 'Powered: yes'"]
        running: false
        onRunningChanged: {
            if (!running) panelRoot.btEnabled = (btProc.exitCode === 0)
        }
    }
    Process {
        id: toggleBtProc
        command: ["/bin/sh", "-c", "echo"]
        running: false
        onRunningChanged: {
            if (!running) btProc.running = true
        }
    }
    function toggleBluetooth() {
        toggleBtProc.command = ["/bin/sh", "-c", btEnabled ? "bluetoothctl power off" : "bluetoothctl power on"]
        toggleBtProc.running = true
    }
    function openBluetoothMenu() {
        openConfigBtProc.running = true
    }
    Process {
        id: openConfigBtProc
        command: ["/usr/bin/qs", "ipc", "call", "configApp", "select", "bluetooth"]
        running: false
    }

    // Estado Volumen & Audio
    property real volumeLevel: 0.65
    property bool volumeMuted: false
    Process {
        id: volProc
        command: ["/bin/sh", "-c", "wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null"]
        running: false
        stdout: SplitParser {
            onRead: line => {
                var m = line.match(/Volume:\s*([0-9.]+)/)
                if (m) panelRoot.volumeLevel = parseFloat(m[1])
                panelRoot.volumeMuted = line.includes("[MUTED]")
            }
        }
    }
    function setVolume(pct) {
        setVolProc.command = ["/bin/sh", "-c", "wpctl set-volume @DEFAULT_AUDIO_SINK@ " + pct.toFixed(2)]
        setVolProc.running = true
        panelRoot.volumeLevel = pct
    }
    Process {
        id: setVolProc
        command: ["/bin/sh", "-c", "echo"]
        running: false
    }
    function toggleMute() {
        toggleMuteProc.running = true
        panelRoot.volumeMuted = !panelRoot.volumeMuted
    }
    Process {
        id: toggleMuteProc
        command: ["/bin/sh", "-c", "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"]
        running: false
    }
    function openAudioMixer() {
        openConfigAudioProc.running = true
    }
    Process {
        id: openConfigAudioProc
        command: ["/usr/bin/qs", "ipc", "call", "configApp", "select", "audio"]
        running: false
    }

    property bool clearingAll: false

    // Colores dinámicos uniformes para Wi-Fi (ON / OFF)
    readonly property color wifiOnColor: Theme.accent
    readonly property color wifiOffColor: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1.0, Theme.surface.hsvValue + 0.06), 1.0)
    readonly property color activeWifiColor: WifiState.wifiEnabled ? wifiOnColor : wifiOffColor

    Process {
        id: toggleWifiRadioProc
        command: ["/bin/sh", "-c", "echo"]
        running: false
    }

    function toggleWifiRadio() {
        var newState = !WifiState.wifiEnabled
        WifiState.wifiEnabled = newState
        toggleWifiRadioProc.command = ["/bin/sh", "-c", newState ? "LC_ALL=C nmcli radio wifi on 2>&1" : "LC_ALL=C nmcli radio wifi off 2>&1"]
        toggleWifiRadioProc.running = false
        toggleWifiRadioProc.running = true
    }

    function updateWifiGeom(btn) {
        if (!btn) return
        var p = btn.mapToItem(panelRoot, 0, 0)
        panelRoot.wifiButtonGeom = {
            x: p.x,
            y: p.y,
            width: btn.width,
            height: btn.height
        }
    }

    function openWifiMenu() {
        if (wifiMenuOpen) return
        if (typeof quickSettingsRow !== "undefined" && quickSettingsRow && quickSettingsRow.wifiBtn) {
            updateWifiGeom(quickSettingsRow.wifiBtn)
        }
        wifiMenuOpen = true
        morphingWifiCard.openMenu()
    }

    function closeWifiMenu() {
        if (!wifiMenuOpen) return
        wifiMenuOpen = false
        morphingWifiCard.closeMenu()
    }

    function resetSubmenus() {
        wifiMenuOpen = false
        morphingWifiCard.closeMenu()
    }

    Component.onCompleted: {
        btProc.running = true
        volProc.running = true
    }

    // ─────────────────────────────────────────────────────────────────────────
    // LAYOUT PRINCIPAL DEL PANEL LATERAL DERECHO
    // ─────────────────────────────────────────────────────────────────────────
    Rectangle {
        id: panelBackground
        anchors.fill: parent
        radius: 24
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1.0, Theme.surface.hsvValue + 0.02), 1.0)

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 18

            // 1. Encabezado Batería / Usuario
            BatteryHeader {}

            // 2. Fila Ajustes Rápidos (Wi-Fi, Bluetooth, Volumen)
            QuickSettingsRow {
                id: quickSettingsRow
                panelRoot: panelRoot
            }

            // 3. Control de Volumen con Slider Cápsula
            VolumeControlRow {
                panelRoot: panelRoot
            }

            // 4. Sección Notificaciones
            NotificationsSection {
                Layout.fillWidth: true
                Layout.fillHeight: true
                panelRoot: panelRoot
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // TARJETA DESPLEGABLE MORPHING WIFI
    // ─────────────────────────────────────────────────────────────────────────
    MorphingCard {
        id: morphingWifiCard
        sourceGeom: panelRoot.wifiButtonGeom
        activeColor: panelRoot.activeWifiColor
        contentTextColor: Theme.textOn(panelRoot.activeWifiColor)
        expandedWidth: Math.max(300, panelRoot.width - 32)
        expandedHeight: Math.max(400, panelRoot.height - 32)

        contentComponent: WifiSubmenu {
            panelRoot: panelRoot
            morphingCard: morphingWifiCard
        }

        onCloseRequested: panelRoot.closeWifiMenu()
    }
}
