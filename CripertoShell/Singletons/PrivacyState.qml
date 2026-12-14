// PrivacyState.qml — Singleton de estado de privacidad (REACTIVO Y ANTI-FLICKER)
//
// Arquitectura de eventos en tiempo real con histéresis anti-parpadeo:
// • Cámara: inotifywait sobre /dev/ + query de app real + histéresis (400ms)
//   • Mic + Cast: pactl subscribe + pw-dump seguro + histéresis (400ms) en removal
// • SSH: gdbus monitor sobre login1 + loginctl seguro + histéresis
// • Auditoría: Seguimiento de sesiones y registro persistente en ~/.local/state
//
// Procesos de suscripción bloquean en llamadas del kernel — CPU 0% en reposo.
// Queries se ejecutan de forma segura sin abortar procesos en vuelo.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

Singleton {
    id: root

    // Listas con detalle (consumidas por PrivacyApplet)
    readonly property alias cameraApps:  cameraAppsModel
    readonly property alias micApps:     micAppsModel
    readonly property alias sshSessions: sshSessionsModel
    readonly property alias castApps:    castAppsModel

    ListModel { id: cameraAppsModel }
    ListModel { id: micAppsModel }
    ListModel { id: sshSessionsModel }
    ListModel { id: castAppsModel }

    // Flags derivados (consumidos por MainPanel y PrivacyDotWindow)
    readonly property bool cameraActive:   cameraAppsModel.count > 0
    readonly property bool micActive:      micAppsModel.count > 0
    readonly property bool sshActive:      sshSessionsModel.count > 0
    readonly property bool castActiveRaw:  castAppsModel.count > 0
    readonly property bool castActive:     castActiveRaw && !RecordingState.recording

    readonly property int iconCount: (micActive ? 1 : 0)
                                   + (cameraActive ? 1 : 0)
                                   + (sshActive ? 1 : 0)
                                   + (castActive ? 1 : 0)

    // Señal compartida del sistema (login1 PrepareForSleep) para evitar duplicar gdbus monitor
    signal prepareForSleep(bool sleeping)

    // Historial / Auditoría de sesiones activas
    property var _activeSessions: ({})
    property bool _destroyed: false

    function _trackSessionStart(deviceType, appName) {
        if (!GeneralConfig.privacyAuditEnabled) return
        var sessKey = deviceType + "::" + appName
        if (!root._activeSessions[sessKey]) {
            root._activeSessions[sessKey] = Math.floor(Date.now() / 1000)
        }
    }

    function _logAuditSession(deviceType, appName) {
        if (!GeneralConfig.privacyAuditEnabled) {
            delete root._activeSessions[deviceType + "::" + appName]
            return
        }
        var sessKey = deviceType + "::" + appName
        var startEpoch = root._activeSessions[sessKey]
        if (startEpoch) {
            delete root._activeSessions[sessKey]
            var endEpoch = Math.floor(Date.now() / 1000)
            var duration = endEpoch - startEpoch
            // Descartar micro-sesiones < 1 segundo (sondas del sistema / udev)
            if (duration >= 1) {
                var loggerPath = ConfigIO.shellDir + "/scripts/runtime/privacy_audit_logger.sh"
                Quickshell.execDetached([
                    loggerPath,
                    "--app", appName,
                    "--device", deviceType,
                    "--start", "" + startEpoch,
                    "--end", "" + endEpoch
                ])
            }
        }
    }

    // Grace Period / Histéresis Anti-Flicker (400ms)
    // Evita que reconexiones transitorias de nodos V4L2 / PipeWire (<400ms)
    // causen parpadeos de 1 cuadro o microsegundos en la píldora.
    property var _pendingCamRemovals:   ({})
    property var _pendingMicRemovals:   ({})
    property var _pendingCastRemovals:  ({})
    property var _pendingSshRemovals:   ({})

    Timer {
        id: hysteresisTimer
        interval: 200
        repeat: true
        running: false
        onTriggered: root._flushPendingRemovals()
    }

    function _scheduleHysteresisCheck() {
        if (!hysteresisTimer.running) hysteresisTimer.start()
    }

    function _flushPendingRemovals() {
        var now = Date.now()
        var hasPending = false

        // 1. Cámara
        var camKeys = Object.keys(_pendingCamRemovals)
        for (var c = 0; c < camKeys.length; c++) {
            var camApp = camKeys[c]
            if (now - _pendingCamRemovals[camApp] >= 400) {
                root._logAuditSession("Cámara", camApp)
                _removeIfExists(cameraAppsModel, camApp, "appName")
                delete _pendingCamRemovals[camApp]
            } else {
                hasPending = true
            }
        }

        // 2. Micrófono
        var micKeys = Object.keys(_pendingMicRemovals)
        for (var m = 0; m < micKeys.length; m++) {
            var micApp = micKeys[m]
            if (now - _pendingMicRemovals[micApp] >= 400) {
                root._logAuditSession("Micrófono", micApp)
                _removeIfExists(micAppsModel, micApp, "appName")
                delete _pendingMicRemovals[micApp]
            } else {
                hasPending = true
            }
        }

        // 3. Cast
        var castKeys = Object.keys(_pendingCastRemovals)
        for (var k = 0; k < castKeys.length; k++) {
            var castApp = castKeys[k]
            if (now - _pendingCastRemovals[castApp] >= 400) {
                _removeIfExists(castAppsModel, castApp, "appName")
                delete _pendingCastRemovals[castApp]
            } else {
                hasPending = true
            }
        }

        // 4. SSH
        var sshKeys = Object.keys(_pendingSshRemovals)
        for (var s = 0; s < sshKeys.length; s++) {
            var sshSess = sshKeys[s]
            if (now - _pendingSshRemovals[sshSess] >= 400) {
                _removeIfExists(sshSessionsModel, sshSess, "sessionInfo")
                delete _pendingSshRemovals[sshSess]
            } else {
                hasPending = true
            }
        }

        if (!hasPending) hysteresisTimer.stop()
    }

    // Helpers para actualizar modelos con histéresis
    function _syncModelWithHysteresis(model, newBuf, key, pendingMap, deviceType) {
        var now = Date.now()

        // Añadir/conservar elementos presentes en newBuf
        for (var i = 0; i < newBuf.length; i++) {
            var val = newBuf[i]
            if (pendingMap[val] !== undefined) {
                delete pendingMap[val]
            }
            if (_addIfMissing(model, val, key)) {
                if (deviceType) root._trackSessionStart(deviceType, val)
            } else if (deviceType) {
                root._trackSessionStart(deviceType, val)
            }
        }

        // Marcar para eliminación pendiente los elementos que no están en newBuf
        for (var j = model.count - 1; j >= 0; j--) {
            var itemVal = model.get(j)[key]
            if (newBuf.indexOf(itemVal) === -1) {
                if (pendingMap[itemVal] === undefined) {
                    pendingMap[itemVal] = now
                    _scheduleHysteresisCheck()
                }
            }
        }
    }

    function _addIfMissing(model, val, key) {
        for (var i = 0; i < model.count; i++) {
            if (model.get(i)[key] === val) return false
        }
        var entry = {}
        entry[key] = val
        model.append(entry)
        return true
    }

    function _removeIfExists(model, val, key) {
        for (var i = model.count - 1; i >= 0; i--) {
            if (model.get(i)[key] === val) model.remove(i)
        }
    }

    // Debounce + trigger seguro para Cámara
    property bool _camDirty: false

    Timer {
        id: camDebounceTimer
        interval: 250
        repeat: false
        onTriggered: {
            if (camQueryProc.running) {
                root._camDirty = true
            } else {
                root._camDirty = false
                camQueryProc.running = true
            }
        }
    }

    function _scheduleCamQuery() {
        root._camDirty = true
        camDebounceTimer.restart()
    }

    // Debounce + trigger seguro para pw-dump
    property bool _pwDirty: false
    property bool _pwInitialized: false
    property bool _pwMissingReported: false

    Timer {
        id: pwDebounceTimer
        interval: 400
        repeat: false
        onTriggered: {
            if (pwQueryProc.running) {
                root._pwDirty = true
            } else {
                root._pwDirty = false
                pwQueryProc.running = true
            }
        }
    }

    function _schedulePwQuery() {
        root._pwDirty = true
        pwDebounceTimer.restart()
    }

    // Debounce + trigger seguro para SSH
    property bool _sshDirty: false

    Timer {
        id: sshDebounceTimer
        interval: 500
        repeat: false
        onTriggered: {
            if (sshQueryProc.running) {
                root._sshDirty = true
            } else {
                root._sshDirty = false
                sshQueryProc.running = true
            }
        }
    }

    function _scheduleSshQuery() {
        root._sshDirty = true
        sshDebounceTimer.restart()
    }

    // 1. CAMARA — inotifywait reactivo sobre /dev/video* + hotplug create/delete en /dev/ + query V4L2
    property var _v4l2CamApps: []
    property var _pwCamApps:   []

    function _syncCombinedCameraModel() {
        var merged = []
        var i
        for (i = 0; i < root._v4l2CamApps.length; i++) {
            if (merged.indexOf(root._v4l2CamApps[i]) === -1)
                merged.push(root._v4l2CamApps[i])
        }
        for (i = 0; i < root._pwCamApps.length; i++) {
            if (merged.indexOf(root._pwCamApps[i]) === -1)
                merged.push(root._pwCamApps[i])
        }
        root._syncModelWithHysteresis(cameraAppsModel, merged, "appName", root._pendingCamRemovals, "Cámara")
        root._flushPendingRemovals()
    }

    Timer {
        id: camHotplugRestartTimer
        interval: 150
        repeat: false
        onTriggered: {
            if (camEventProc.running) camEventProc.running = false
            camEventProc.running = true
        }
    }

    Process {
        id: camEventProc
        command: ["bash", "-c",
            "shopt -s nullglob; devs=(/dev/video[0-9]*); " +
            "[ ${#devs[@]} -gt 0 ] && exec inotifywait -m -e open -e close --format '%e:%f' \"${devs[@]}\" 2>/dev/null"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                root._scheduleCamQuery()
                root._schedulePwQuery()
            }
        }
    }

    property int _camHotplugRetries: 0
    Timer {
        id: camHotplugRetryTimer
        repeat: false
        onTriggered: { if (!root._destroyed) camHotplugProc.running = true }
    }

    Process {
        id: camHotplugProc
        command: ["sh", "-c",
            "command -v inotifywait >/dev/null 2>&1 || exit 127; " +
            "exec inotifywait -m -e create -e delete --format '%e:%f' --include 'video[0-9]' /dev/ 2>/dev/null"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                root._camHotplugRetries = 0
                camHotplugRestartTimer.restart()
                root._scheduleCamQuery()
                root._schedulePwQuery()
            }
        }
        onExited: (code, status) => {
            if (root._destroyed || code === 127 || code === 126) return
            if (root._camHotplugRetries < 5) {
                var delay = 1000 * Math.pow(2, root._camHotplugRetries)
                root._camHotplugRetries++
                camHotplugRetryTimer.interval = delay
                camHotplugRetryTimer.restart()
            }
        }
    }

    Process {
        id: camQueryProc
        property var tempCamBuf: []
        command: [ConfigIO.shellDir + "/scripts/runtime/privacy_camera_query.sh"]
        running: false
        onStarted: tempCamBuf = []
        stdout: SplitParser {
            onRead: line => {
                var name = line.trim()
                if (name && camQueryProc.tempCamBuf.indexOf(name) === -1) {
                    camQueryProc.tempCamBuf.push(name)
                }
            }
        }
        onExited: (code, status) => {
            if (code === 0) {
                // Sincronizar modelo combinado (V4L2 + PipeWire) con histéresis anti-parpadeo
                root._v4l2CamApps = tempCamBuf.slice()
                root._syncCombinedCameraModel()
            } else {
                console.warn("[PrivacyState] camQueryProc falló, code:", code)
            }
            tempCamBuf = []

            if (root._camDirty) {
                root._camDirty = false
                if (code !== 127 && code !== 126)
                    camDebounceTimer.restart()
            }
        }
    }

    // 2. MICROFONO + CAST — pactl subscribe + pw-dump con debounce
    property int _pwSubRetries: 0
    Timer {
        id: pwSubRetryTimer
        repeat: false
        onTriggered: { if (!root._destroyed) pwSubscribeProc.running = true }
    }

    Process {
        id: pwSubscribeProc
        command: ["sh", "-c", "command -v pactl >/dev/null 2>&1 || exit 127; LC_ALL=C exec pactl subscribe 2>/dev/null"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                root._pwSubRetries = 0
                var isChange = line.indexOf("change") !== -1
                if (!isChange && (line.indexOf("source-output") !== -1 || line.indexOf("sink-input") !== -1 ||
                    line.indexOf("client") !== -1 || line.indexOf("source") !== -1 ||
                    line.indexOf("card") !== -1 || line.indexOf("server") !== -1)) {
                    root._schedulePwQuery()
                }
            }
        }
        onExited: (code, status) => {
            if (root._destroyed || code === 127 || code === 126) return
            if (root._pwSubRetries < 5) {
                var delay = 1000 * Math.pow(2, root._pwSubRetries)
                root._pwSubRetries++
                pwSubRetryTimer.interval = delay
                pwSubRetryTimer.restart()
            }
        }
    }

    Process {
        id: pwQueryProc
        property var tempMicBuf:  []
        property var tempCastBuf: []
        property var tempCamBuf:  []
        command: ["bash", "-c",
            "command -v pw-dump >/dev/null 2>&1 || exit 127; " +
            "command -v jq >/dev/null 2>&1 || exit 127; " +
            "set -o pipefail; " +
            "pw-dump 2>/dev/null | jq -r '" +
            ". as $data | " +
            "($data | map(select((.type // \"\" | contains(\"Node\")) and (.info.props[\"media.class\"]? == \"Audio/Source\") and (.info.props[\"node.name\"]? // \"\" | (startswith(\"alsa_input.\") or startswith(\"bluez_input.\")))) | .id)) as $physical_mic_ids | " +
            "($data | map(select((.type // \"\" | contains(\"Link\")) and (.info[\"output-node-id\"]? as $out | $physical_mic_ids | contains([$out]))) | .info[\"input-node-id\"]?)) as $active_mic_stream_ids | " +
            "($data | map(select((.type // \"\" | contains(\"Node\")) and (.info.state? == \"running\" or .info.state? == \"idle\") and ((.info.props[\"media.class\"]? // \"\") as $mc | $mc == \"Stream/Input/Audio\" or ($mc | startswith(\"Stream/Input\"))) and (.id as $id | $active_mic_stream_ids | contains([$id]))) | (.info.props[\"application.name\"]? // .info.props[\"node.name\"]?)) | unique) as $mics | " +
            "($data | map(select((.type // \"\" | contains(\"Node\")) and (.info.state? == \"running\" or .info.state? == \"idle\") and (.info.props[\"media.class\"]? as $mc | $mc == \"Stream/Output/Video\" or $mc == \"Video/Source\") and ((.info.props[\"application.name\"]? // \"\" | ascii_downcase | contains(\"portal\")) or (.info.props[\"node.name\"]? // \"\" | ascii_downcase | (contains(\"xdpw\") or contains(\"screencast\"))))) | .id)) as $portal_ids | " +
            "($data | map(select((.type // \"\" | contains(\"Link\")) and (.info[\"output-node-id\"]? as $out | $portal_ids | contains([$out]))) | .info[\"input-node-id\"]?)) as $consumer_ids | " +
            "($data | map(select((.type // \"\" | contains(\"Node\")) and (.id as $id | $consumer_ids | contains([$id]))) | (.info.props[\"application.name\"]? // .info.props[\"node.name\"]?)) | unique) as $casts | " +
            "($data | map(select((.type // \"\" | contains(\"Node\")) and (.info.props[\"media.class\"]? == \"Video/Source\")) | .id)) as $cam_srcs | " +
            "($data | map(select((.type // \"\" | contains(\"Link\")) and (.info[\"output-node-id\"]? as $out | $cam_srcs | contains([$out]))) | .info[\"input-node-id\"]?)) as $cam_links | " +
            "($data | map(select((.type // \"\" | contains(\"Node\")) and (.id as $id | $cam_links | contains([$id]))) | (.info.props[\"application.name\"]? // .info.props[\"node.name\"]?)) | unique) as $cams | " +
            "(($mics[]? | \"MIC:\" + .), ($casts[]? | \"CAST:\" + .), ($cams[]? | \"CAM:\" + .))" +
            "'"]
        running: false
        onStarted: {
            tempMicBuf = []
            tempCastBuf = []
            tempCamBuf = []
        }
        stdout: SplitParser {
            onRead: line => {
                var name = line.trim()
                if (!name) return
                if (name.indexOf("MIC:") === 0) {
                    var micName = name.substring(4)
                    if (micName && micName !== "null")
                        pwQueryProc.tempMicBuf.push(micName)
                } else if (name.indexOf("CAST:") === 0) {
                    if (!RecordingState.recording)
                        pwQueryProc.tempCastBuf.push(name.substring(5))
                } else if (name.indexOf("CAM:") === 0) {
                    var camName = name.substring(4)
                    if (camName && camName !== "null" && pwQueryProc.tempCamBuf.indexOf(camName) === -1)
                        pwQueryProc.tempCamBuf.push(camName)
                }
            }
        }
        onExited: (code, status) => {
            if (code === 0) {
                // Sincronizar modelos con histéresis anti-parpadeo
                root._syncModelWithHysteresis(micAppsModel,  tempMicBuf,  "appName", root._pendingMicRemovals, "Micrófono")
                root._syncModelWithHysteresis(castAppsModel, tempCastBuf, "appName", root._pendingCastRemovals)
                root._pwCamApps = tempCamBuf.slice()
                root._syncCombinedCameraModel()

                if (!root._pwInitialized) {
                    root._pwInitialized = true
                    console.log("✓ pw-dump inicializado (mic + cast + cam)")
                }
            } else {
                if (code === 127 || code === 126) {
                    if (!root._pwMissingReported) {
                        root._pwMissingReported = true
                        console.warn("[PrivacyState] pw-dump o jq no encontrado (code=" + code + ")")
                        if (typeof DependencyService !== "undefined")
                            DependencyService.reportMissing("pw-dump", "Privacy Monitor")
                    }
                } else {
                    console.warn("[PrivacyState] pwQueryProc falló, code:", code)
                }
            }

            tempMicBuf = []
            tempCastBuf = []
            tempCamBuf = []

            // Re-ejecutar si llegaron más eventos mientras pw-dump corría (solo si no faltan binarios)
            if (root._pwDirty) {
                root._pwDirty = false
                if (code !== 127 && code !== 126)
                    pwDebounceTimer.restart()
            }
        }
    }

    // 3. SSH — gdbus monitor sobre login1 + loginctl con debounce
    property int _sshSubRetries: 0
    Timer {
        id: sshSubRetryTimer
        repeat: false
        onTriggered: { if (!root._destroyed) sshSubscribeProc.running = true }
    }

    Process {
        id: sshSubscribeProc
        command: ["sh", "-c",
            "command -v gdbus >/dev/null 2>&1 || exit 127; " +
            "exec gdbus monitor --system --dest org.freedesktop.login1 --object-path /org/freedesktop/login1 2>/dev/null"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                root._sshSubRetries = 0
                if (line.indexOf("PrepareForSleep") !== -1) {
                    if (line.indexOf("true") !== -1) {
                        root.prepareForSleep(true)
                    } else if (line.indexOf("false") !== -1) {
                        root.prepareForSleep(false)
                    }
                }
                if (line.indexOf("SessionNew") !== -1 || line.indexOf("SessionRemoved") !== -1) {
                    root._scheduleSshQuery()
                }
            }
        }
        onExited: (code, status) => {
            if (root._destroyed || code === 127 || code === 126) return
            if (root._sshSubRetries < 5) {
                var delay = 1000 * Math.pow(2, root._sshSubRetries)
                root._sshSubRetries++
                sshSubRetryTimer.interval = delay
                sshSubRetryTimer.restart()
            }
        }
    }

    Process {
        id: sshQueryProc
        property var tempSshBuf: []
        command: ["sh", "-c",
            "loginctl list-sessions --no-legend 2>/dev/null | awk '{print $1}' | while read -r id; do " +
            "  loginctl show-session \"$id\" -p Remote -p Name -p RemoteHost 2>/dev/null | { " +
            "    remote=\"\"; name=\"\"; rhost=\"\"; " +
            "    while IFS='=' read -r k v; do " +
            "      case \"$k\" in Remote) remote=\"$v\";; Name) name=\"$v\";; RemoteHost) rhost=\"$v\";; esac; " +
            "    done; " +
            "    [ \"$remote\" = \"yes\" ] && echo \"${name} @ ${rhost:-?}\"; " +
            "  }; " +
            "done; " +
            "ps -eo args= 2>/dev/null | awk '/^sshd: [^ ]+@notty/ {sub(/^sshd: /,\"\"); sub(/@notty/,\"\"); print $0\" (sftp)\"}'"]
        running: false
        onStarted: tempSshBuf = []
        stdout: SplitParser {
            onRead: line => {
                var name = line.trim()
                if (name) sshQueryProc.tempSshBuf.push(name)
            }
        }
        onExited: (code, status) => {
            if (code === 0) {
                root._syncModelWithHysteresis(sshSessionsModel, tempSshBuf, "sessionInfo", root._pendingSshRemovals)
                root._flushPendingRemovals()
            }
            tempSshBuf = []

            if (root._sshDirty) {
                root._sshDirty = false
                sshDebounceTimer.restart()
            }
        }
    }

    // 4. inicializacion y limpieza de procesos
    Component.onCompleted: {
        camQueryProc.running = true
        pwQueryProc.running = true
        sshQueryProc.running = true
    }

    Component.onDestruction: {
        root._destroyed = true
        // Registrar cualquier sesión que siga activa al cerrar/recargar si la auditoría está activa
        if (GeneralConfig.privacyAuditEnabled) {
            var nowEpoch = Math.floor(Date.now() / 1000)
            var keys = Object.keys(root._activeSessions)
            var loggerPath = ConfigIO.shellDir + "/scripts/runtime/privacy_audit_logger.sh"
            for (var i = 0; i < keys.length; i++) {
                var k = keys[i]
                var parts = k.split("::")
                var startEpoch = root._activeSessions[k]
                if (parts.length >= 2 && startEpoch && (nowEpoch - startEpoch >= 1)) {
                    Quickshell.execDetached([
                        loggerPath,
                        "--app", parts[1],
                        "--device", parts[0],
                        "--start", "" + startEpoch,
                        "--end", "" + nowEpoch
                    ])
                }
            }
        }

        hysteresisTimer.stop()
        camDebounceTimer.stop()
        pwDebounceTimer.stop()
        sshDebounceTimer.stop()
        camHotplugRestartTimer.stop()
        camHotplugRetryTimer.stop()
        pwSubRetryTimer.stop()
        sshSubRetryTimer.stop()
        if (camEventProc.running)     camEventProc.running     = false
        if (camHotplugProc.running)   camHotplugProc.running   = false
        if (camQueryProc.running)     camQueryProc.running     = false
        if (pwSubscribeProc.running)  pwSubscribeProc.running  = false
        if (pwQueryProc.running)      pwQueryProc.running      = false
        if (sshSubscribeProc.running) sshSubscribeProc.running = false
        if (sshQueryProc.running)     sshQueryProc.running     = false
    }

    // Sondeo de respaldo (10 segundos) para reconciliación y limpieza (solo con indicadores activos)
    Timer {
        interval: 10000
        repeat: true
        running: root.iconCount > 0
        triggeredOnStart: false
        onTriggered: {
            if (root.cameraActive) {
                root._scheduleCamQuery()
                root._schedulePwQuery()
            } else if (root.micActive || root.castActive) {
                root._schedulePwQuery()
            }
            if (root.sshActive) {
                root._scheduleSshQuery()
            }
        }
    }
}
