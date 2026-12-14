// DateTimeState.qml — estado + acciones del módulo "Fecha y hora".
//
// Estado leído de systemd via timedatectl (poll 5s + refresh tras cambios).
// Listado de zonas + coordenadas (zone.tab) cacheados al arranque.
// Acciones via `sudo -A timedatectl ...` → SudoAskDialog GUI.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

Singleton {
    id: root

    // Estado expuesto
    property bool ntpEnabled: true
    property bool ntpSynchronized: false
    property string timezone: ""

    property var timezones: []                  // ["America/Argentina/Cordoba", ...]
    property var regionMap: ({})                // { "America": ["Argentina/Cordoba", ...] }
    property var regionKeys: []                 // ["Africa", "America", ...] sorted
    property var tzCoords: ({})                 // { "America/...": { lat: -31.4, lng: -64.18 } }

    readonly property var regionLabels: ({
        "Africa":     I18n.t("config.datetime.region_africa", "África"),
        "America":    I18n.t("config.datetime.region_america", "América"),
        "Antarctica": I18n.t("config.datetime.region_antarctica", "Antártida"),
        "Arctic":     I18n.t("config.datetime.region_arctic", "Ártico"),
        "Asia":       I18n.t("config.datetime.region_asia", "Asia"),
        "Atlantic":   I18n.t("config.datetime.region_atlantic", "Atlántico"),
        "Australia":  I18n.t("config.datetime.region_australia", "Australia"),
        "Europe":     I18n.t("config.datetime.region_europe", "Europa"),
        "Indian":     I18n.t("config.datetime.region_indian", "Índico"),
        "Pacific":    I18n.t("config.datetime.region_pacific", "Pacífico"),
        "Etc":        I18n.t("config.datetime.region_etc", "Otras")
    })

    property bool applyInFlight: false
    signal applySucceeded()
    signal applyFailed(string reason)

    function regionOf(tz) {
        var i = tz.indexOf("/")
        return i > 0 ? tz.substring(0, i) : tz
    }
    function cityOf(tz) {
        var i = tz.indexOf("/")
        return i > 0 ? tz.substring(i + 1).replace(/_/g, " ").replace(/\//g, ", ") : tz
    }
    function regionLabel(k) {
        return regionLabels[k] || k
    }

    // Poll de estado
    Process {
        id: showProc
        command: ["timedatectl", "show"]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = text.split("\n")
                for (var i = 0; i < lines.length; i++) {
                    var ln = lines[i].trim()
                    var eq = ln.indexOf("=")
                    if (eq <= 0) continue
                    var k = ln.substring(0, eq)
                    var v = ln.substring(eq + 1)
                    if (k === "NTP")             root.ntpEnabled      = (v === "yes")
                    else if (k === "Timezone")    root.timezone        = v
                    else if (k === "NTPSynchronized") root.ntpSynchronized = (v === "yes")
                }
            }
        }
    }

    function refreshNow() {
        showProc.running = false
        showProc.running = true
    }

    readonly property bool isNeeded: ConfigAppState.visible && ConfigAppState.activeModuleId === "datetime"

    onIsNeededChanged: {
        if (isNeeded) {
            refreshNow()
        }
    }

    Timer {
        id: refreshTimer
        interval: 5000; running: root.isNeeded; repeat: true
        onTriggered: root.refreshNow()
    }

    // Listado de zonas
    Process {
        id: listProc
        running: root.isNeeded && root.timezones.length === 0
        command: ["timedatectl", "list-timezones"]
        stdout: StdioCollector {
            onStreamFinished: {
                var tzs = []
                var map = ({})
                var lines = text.split("\n")
                for (var i = 0; i < lines.length; i++) {
                    var tz = lines[i].trim()
                    if (tz === "") continue
                    tzs.push(tz)
                    var slash = tz.indexOf("/")
                    var region = slash > 0 ? tz.substring(0, slash) : tz
                    var city   = slash > 0 ? tz.substring(slash + 1) : ""
                    if (!map[region]) map[region] = []
                    map[region].push(city)
                }
                for (var r in map) map[r].sort()
                var keys = Object.keys(map).sort()
                root.timezones = tzs
                root.regionMap = map
                root.regionKeys = keys
            }
        }
    }

    // Coordenadas (zone.tab)
    function _parseISO6709(s) {
        // Formato: ±DDMM±DDDMM o ±DDMMSS±DDDMMSS
        var m = s.match(/^([+-])(\d{2})(\d{2})(\d{2})?([+-])(\d{3})(\d{2})(\d{2})?$/)
        if (!m) return null
        var latSign = m[1] === "-" ? -1 : 1
        var latD = parseInt(m[2], 10)
        var latM = parseInt(m[3], 10)
        var latS = m[4] ? parseInt(m[4], 10) : 0
        var lngSign = m[5] === "-" ? -1 : 1
        var lngD = parseInt(m[6], 10)
        var lngM = parseInt(m[7], 10)
        var lngS = m[8] ? parseInt(m[8], 10) : 0
        return {
            lat: latSign * (latD + latM / 60 + latS / 3600),
            lng: lngSign * (lngD + lngM / 60 + lngS / 3600)
        }
    }

    Process {
        id: zoneTabProc
        running: root.isNeeded && Object.keys(root.tzCoords).length === 0
        command: ["cat", "/usr/share/zoneinfo/zone.tab"]
        stdout: StdioCollector {
            onStreamFinished: {
                var coords = ({})
                var lines = text.split("\n")
                for (var i = 0; i < lines.length; i++) {
                    var ln = lines[i]
                    if (ln === "" || ln.charAt(0) === "#") continue
                    var parts = ln.split("\t")
                    if (parts.length < 3) continue
                    var c = root._parseISO6709(parts[1])
                    if (c) coords[parts[2]] = c
                }
                root.tzCoords = coords
            }
        }
    }

    // Acciones (sudo -A)
    property string _queueNtp: ""           // "true", "false", or "" → skip
    property string _queueTz:  ""
    property string _queueDateTime: ""
    property bool   _queueResync: false     // restart systemd-timesyncd para sync inmediato

    function applyChanges(pendingNtp, pendingTz, pendingDateTime, forceResync) {
        // pendingDateTime: "YYYY-MM-DD HH:MM:SS" or "" → skip
        // forceResync: true cuando el usuario alternó NTP off→on sin cambio de estado neto
        var ntpChanged = (pendingNtp !== null && pendingNtp !== root.ntpEnabled)
        _queueNtp      = (ntpChanged || (forceResync && pendingNtp)) ? (pendingNtp ? "true" : "false") : ""
        _queueTz       = (pendingTz  === ""   || pendingTz  === root.timezone)   ? "" : pendingTz
        _queueDateTime = pendingDateTime || ""
        // Resync si NTP se activa (off→on) o si se fuerza resync con NTP on.
        _queueResync   = (ntpChanged && pendingNtp === true) || (forceResync === true && pendingNtp === true)
        if (_queueNtp === "" && _queueTz === "" && _queueDateTime === "" && !_queueResync) {
            return
        }
        applyInFlight = true
        _runNext()
    }

    function _askpassEnv() {
        return "SUDO_ASKPASS=" + ConfigIO.shellDir + "/modules/polkit/asksudo"
    }

    function _runNext() {
        if (_queueNtp !== "") {
            applyProc.command = ["env", _askpassEnv(), "sudo", "-A", "timedatectl", "set-ntp", _queueNtp]
            _queueNtp = ""
            applyProc.running = false
            applyProc.running = true
            return
        }
        if (_queueTz !== "") {
            applyProc.command = ["env", _askpassEnv(), "sudo", "-A", "timedatectl", "set-timezone", _queueTz]
            _queueTz = ""
            applyProc.running = false
            applyProc.running = true
            return
        }
        if (_queueDateTime !== "") {
            applyProc.command = ["env", _askpassEnv(), "sudo", "-A", "timedatectl", "set-time", _queueDateTime]
            _queueDateTime = ""
            applyProc.running = false
            applyProc.running = true
            return
        }
        if (_queueResync) {
            // Restart demonio NTP activo (systemd-timesyncd / chronyd / ntpd) para sync inmediato.
            applyProc.command = [
                "env", _askpassEnv(), "sudo", "-A", "sh", "-c",
                "for svc in systemd-timesyncd.service chronyd.service ntpd.service; do " +
                "  if systemctl is-active --quiet \"$svc\" 2>/dev/null; then exec systemctl restart \"$svc\"; fi; " +
                "done; exit 0"
            ]
            _queueResync = false
            applyProc.running = false
            applyProc.running = true
            return
        }
        applyInFlight = false
        refreshNow()
        root.applySucceeded()
    }

    Process {
        id: applyProc
        stderr: StdioCollector {}
        onExited: function(exitCode, exitStatus) {
            if (exitCode !== 0) {
                root._queueNtp = ""
                root._queueTz = ""
                root._queueDateTime = ""
                root._queueResync = false
                root.applyInFlight = false
                root.refreshNow()
                root.applyFailed("exit " + exitCode)
                return
            }
            root._runNext()
        }
    }

    Component.onCompleted: refreshNow()

    Component.onDestruction: {
        refreshTimer.stop()
        if (showProc.running)    showProc.running    = false
        if (listProc.running)    listProc.running    = false
        if (zoneTabProc.running) zoneTabProc.running = false
        if (applyProc.running)   applyProc.running   = false
    }
}
