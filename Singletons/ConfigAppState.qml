// ConfigAppState.qml — singleton de estado UI de la Config App.
//
// Mantiene visible + activeModuleId. La ventana en sí vive como Scope +
// LazyLoader en modules/settings/ConfigApp.qml (igual patrón que OverviewApplet).

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0

Singleton {
    id: root

    property bool visible: false
    property string activeModuleId: "thispc"
    property string searchQuery: ""
    property string autoScrollTo: ""

    // Contexto efímero para preseleccionar red WiFi + abrir password input.
    // WifiManager los lee en onWifiAutoSelectSsidChanged + Component.onCompleted
    // y los resetea para que cierre/reapertura no re-dispare.
    property string wifiAutoSelectSsid: ""
    property bool   wifiAutoOpenPassword: false

    // Persiste en disco mediante FileView — evita QSettings (orgName/domain).
    property string hotspotEditSsid: ""
    property string hotspotEditPass: ""
    property bool _hsReady: false
    property bool _hsLoadingKeyring: false

    Connections {
        target: ConfigIO
        function onKeyringPasswordResolved(moduleId, key, password) {
            if (moduleId === "hotspot" && key === "password") {
                root._hsLoadingKeyring = true
                root.hotspotEditPass = password
                root._hsLoadingKeyring = false
            }
        }
    }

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
                if (d.pass !== undefined) {
                    var val = d.pass
                    if (val.startsWith("keyring:")) {
                        ConfigIO.lookupPassword("hotspot", "password")
                    } else if (val.startsWith("enc:")) {
                        try {
                            root.hotspotEditPass = ConfigIO.decryptSha256Ctr(ConfigIO.encryptionKey, val.substring(4))
                        } catch(e) {
                            root.hotspotEditPass = ""
                        }
                    } else {
                        root.hotspotEditPass = val
                    }
                }
            } catch(e) {}
            root._hsReady = true
        }
        onLoadFailed: {
            root._hsReady = true
            _hsSave()
        }
    }

    onHotspotEditSsidChanged: { if (_hsReady) _hsSave() }
    onHotspotEditPassChanged: { if (_hsReady && !_hsLoadingKeyring) _hsSave() }

    function _hsSave() {
        var valToSave = ""
        if (root.hotspotEditPass !== "") {
            if (ConfigIO.secretToolAvailable) {
                valToSave = "keyring:hotspot/password"
                ConfigIO.storePassword("hotspot", "password", root.hotspotEditPass)
            } else {
                try {
                    valToSave = "enc:" + ConfigIO.encryptSha256Ctr(ConfigIO.encryptionKey, root.hotspotEditPass)
                } catch(e) {
                    valToSave = ""
                }
            }
        } else {
            if (ConfigIO.secretToolAvailable) {
                ConfigIO.clearPassword("hotspot", "password")
            }
        }
        _hsFile.setText(JSON.stringify({ ssid: root.hotspotEditSsid, pass: valToSave }))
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
