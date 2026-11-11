pragma Singleton
import Quickshell
import QtQuick

Singleton {
    id: root

    // ── Estado canónico de Bluetooth (SSOT) ──────────────────────────────────
    property bool   available:    false
    property bool   enabled:      false
    property bool   discovering:  false
    property string adapterName:  ""
    property string adapterPath:  ""

    // Listas de dispositivos normalizados:
    // [{ address, name, alias, icon, connected, paired, battery, state }]
    property var    connectedDevices: []
    property var    pairedDevices:    []

    readonly property bool   hasConnectedDevice: (connectedDevices && connectedDevices.length > 0)
    readonly property string firstConnectedDeviceName: (hasConnectedDevice && connectedDevices[0] && connectedDevices[0].name) ? connectedDevices[0].name : ""

    // ── Señales de Intención (Unidirectional Actions) ────────────────────────
    signal requestPower(bool enable)
    signal requestConnect(string address)
    signal requestDisconnect(string address)
    signal requestResync()

    // ── Métodos de Acción Públicos ───────────────────────────────────────────
    function togglePower() {
        requestPower(!root.enabled)
    }

    function setPower(enable) {
        requestPower(enable)
    }

    function connectDevice(address) {
        if (address) requestConnect(address)
    }

    function disconnectDevice(address) {
        if (address) requestDisconnect(address)
    }

    function resync() {
        requestResync()
    }
}
