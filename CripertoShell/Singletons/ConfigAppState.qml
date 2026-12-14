// ConfigAppState.qml — singleton de estado UI de la Config App.
//
// Mantiene visible + activeModuleId. La ventana en sí vive como Scope +
// LazyLoader en modules/settings/ConfigApp.qml (igual patrón que OverviewApplet).

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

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
        atomicWrites: true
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

    Timer {
        id: _hsSaveTimer
        interval: 400
        repeat: false
        onTriggered: root._performHsSave()
    }

    function _hsSave() {
        _hsSaveTimer.restart()
    }

    function _performHsSave() {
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

    Component.onDestruction: {
        if (_hsSaveTimer.running) {
            _hsSaveTimer.stop()
            _performHsSave()
        }
        _hsFile.waitForJob()
        _recentFile.waitForJob()
    }

    // Historial de los últimos 8 módulos abiertos (MRU)
    readonly property var defaultModuleIds: ["audio", "wifi", "bluetooth", "displays", "theme", "wallpaper", "shortcuts", "thispc"]
    property var recentModuleIds: ["audio", "wifi", "bluetooth", "displays", "theme", "wallpaper", "shortcuts", "thispc"]
    property bool _recentReady: false

    FileView {
        id: _recentFile
        path: Quickshell.dataPath("config_recent_modules.json")
        preload: true
        watchChanges: false
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                var d = JSON.parse(text())
                if (Array.isArray(d)) {
                    var merged = []
                    var seen = ({})
                    for (var i = 0; i < d.length; i++) {
                        var id = d[i] === "hyprland" ? "hyprland_general" : d[i]
                        if (typeof id === "string" && id !== "" && !seen[id]) {
                            seen[id] = true
                            merged.push(id)
                        }
                    }
                    for (var j = 0; j < root.defaultModuleIds.length; j++) {
                        var defId = root.defaultModuleIds[j]
                        if (!seen[defId]) {
                            seen[defId] = true
                            merged.push(defId)
                        }
                    }
                    root.recentModuleIds = merged.slice(0, 8)
                } else {
                    root.recentModuleIds = root.defaultModuleIds.slice()
                    _saveRecentModules()
                }
            } catch(e) {
                root.recentModuleIds = root.defaultModuleIds.slice()
                _saveRecentModules()
            }
            root._recentReady = true
        }
        onLoadFailed: {
            root.recentModuleIds = root.defaultModuleIds.slice()
            root._recentReady = true
            _saveRecentModules()
        }
    }

    function _saveRecentModules() {
        if (!_recentReady) return
        _recentFile.setText(JSON.stringify(root.recentModuleIds))
    }

    function recordRecentModule(moduleId) {
        if (!moduleId || moduleId === "test") return
        var list = root.recentModuleIds.slice()
        var idx = list.indexOf(moduleId)
        if (idx !== -1) {
            list.splice(idx, 1)
        }
        list.unshift(moduleId)
        var seen = ({})
        for (var i = 0; i < list.length; i++) seen[list[i]] = true
        for (var j = 0; j < root.defaultModuleIds.length; j++) {
            var defId = root.defaultModuleIds[j]
            if (!seen[defId] && list.length < 8) {
                seen[defId] = true
                list.push(defId)
            }
        }
        root.recentModuleIds = list.slice(0, 8)
        _saveRecentModules()
    }

    onActiveModuleIdChanged: {
        if (visible && activeModuleId) {
            recordRecentModule(activeModuleId)
        }
    }

    onVisibleChanged: {
        if (visible && activeModuleId) {
            recordRecentModule(activeModuleId)
        }
    }

    property bool _hostRegistered: false
    signal requestShow(string mode, string moduleId, string ssid, bool requiresPassword)

    function open()   { visible = true }
    function close()  { visible = false }
    function toggle() { visible = !visible }

    // Apertura/navegación workspace-aware y resiliente a cierres externos vía host ConfigApp (o IPC fallback).
    function openWindow() {
        if (_hostRegistered) {
            requestShow("open", "", "", false)
        } else {
            Quickshell.execDetached(["qs", "-c", "CripertoShell", "ipc", "call", "configApp", "open"])
        }
    }

    function selectWindow(moduleId) {
        if (!moduleId) {
            openWindow()
            return
        }
        if (_hostRegistered) {
            requestShow("select", moduleId, "", false)
        } else {
            Quickshell.execDetached(["qs", "-c", "CripertoShell", "ipc", "call", "configApp", "select", moduleId])
        }
    }

    function select(moduleId) {
        var targetId = moduleId === "hyprland" ? "hyprland_general" : moduleId
        if (targetId === "bluetooth" && !BluetoothState.available)
            targetId = "wifi"
        activeModuleId = targetId
        recordRecentModule(targetId)
        if (!visible) open()
    }

    function selectWifi(ssid, requiresPassword) {
        wifiAutoSelectSsid = ssid || ""
        wifiAutoOpenPassword = !!requiresPassword
        select("wifi")
    }
}
