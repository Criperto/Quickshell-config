// ConfigAppState.qml — singleton de estado UI de la Config App.
//
// Mantiene visible + activeModuleId. La ventana en sí vive como Scope +
// LazyLoader en config/ConfigApp.qml (igual patrón que OverviewApplet).

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool visible: false
    property string activeModuleId: "thispc"

    // Contexto efímero para preseleccionar red WiFi + abrir password input.
    // WifiManager los lee en onWifiAutoSelectSsidChanged + Component.onCompleted
    // y los resetea para que cierre/reapertura no re-dispare.
    property string wifiAutoSelectSsid: ""
    property bool   wifiAutoOpenPassword: false

    // Persiste en disco mediante FileView — evita QSettings (orgName/domain).
    property string hotspotEditSsid: ""
    property string hotspotEditPass: ""
    property bool _hsReady: false

    FileView {
        id: _hsFile
        path: Quickshell.dataPath("hotspot.json")
        preload: true
        watchChanges: false
        printErrors: false
        onLoaded: {
            try {
                var d = JSON.parse(text())
                if (d.ssid !== undefined) root.hotspotEditSsid = d.ssid
                if (d.pass !== undefined) root.hotspotEditPass = d.pass
            } catch(e) {}
            root._hsReady = true
        }
        onLoadFailed: {
            root._hsReady = true
            _hsSave()
        }
    }

    onHotspotEditSsidChanged: { if (_hsReady) _hsSave() }
    onHotspotEditPassChanged: { if (_hsReady) _hsSave() }

    function _hsSave() {
        _hsFile.setText(JSON.stringify({ ssid: root.hotspotEditSsid, pass: root.hotspotEditPass }))
    }

    function open()   { visible = true }
    function close()  { visible = false }
    function toggle() { visible = !visible }

    function select(moduleId) {
        activeModuleId = moduleId
        if (!visible) open()
    }

    function selectWifi(ssid, requiresPassword) {
        wifiAutoSelectSsid = ssid || ""
        wifiAutoOpenPassword = !!requiresPassword
        select("wifi")
    }
}
