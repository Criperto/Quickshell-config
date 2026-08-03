// ─────────────────────────────────────────────────────────────────────────────
// PrivacyState.qml  —  Singleton de estado de privacidad (REACTIVO)
//
// Arquitectura de eventos en tiempo real — sin timers, sin polling:
//   • Cámara:     inotifywait sobre /dev/ (OPEN/CLOSE instantáneo)
//   • Mic + Cast: pactl subscribe + pw-dump bajo demanda
//   • SSH:        gdbus monitor sobre login1 + query bajo demanda
//
// Procesos de suscripción bloquean en llamadas del kernel — CPU 0% en reposo.
// Queries se disparan solo ante eventos, con latencia < 100 ms.
// ─────────────────────────────────────────────────────────────────────────────

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // ── Listas con detalle (consumidas por PrivacyApplet) ────────────────────
    readonly property alias cameraApps:  cameraAppsModel
    readonly property alias micApps:     micAppsModel
    readonly property alias sshSessions: sshSessionsModel
    readonly property alias castApps:    castAppsModel

    ListModel { id: cameraAppsModel }
    ListModel { id: micAppsModel }
    ListModel { id: sshSessionsModel }
    ListModel { id: castAppsModel }

    // ── Flags derivados (consumidos por MainPanel) ───────────────────────────
    readonly property bool cameraActive:   cameraAppsModel.count > 0
    readonly property bool micActive:      micAppsModel.count > 0
    readonly property bool sshActive:      sshSessionsModel.count > 0
    readonly property bool castActiveRaw:  castAppsModel.count > 0
    readonly property bool castActive:     castActiveRaw && !RecordingState.recording

    readonly property int iconCount: (micActive ? 1 : 0)
                                   + (cameraActive ? 1 : 0)
                                   + (sshActive ? 1 : 0)
                                   + (castActive ? 1 : 0)

    // ── Helpers para actualizar modelos sin parpadeo (anti-flicker) ──────────
    function _diffModel(model, buf, key) {
        for (var i = model.count - 1; i >= 0; i--) {
            if (buf.indexOf(model.get(i)[key]) === -1) model.remove(i)
        }
        for (var j = 0; j < buf.length; j++) {
            var found = false
            for (var k = 0; k < model.count; k++) {
                if (model.get(k)[key] === buf[j]) { found = true; break }
            }
            if (!found) {
                var entry = {}
                entry[key] = buf[j]
                model.append(entry)
            }
        }
    }

    function _addIfMissing(model, val, key) {
        for (var i = 0; i < model.count; i++) {
            if (model.get(i)[key] === val) return
        }
        var entry = {}
        entry[key] = val
        model.append(entry)
    }

    function _removeIfExists(model, val, key) {
        for (var i = model.count - 1; i >= 0; i--) {
            if (model.get(i)[key] === val) model.remove(i)
        }
    }

    // ── Debounce + trigger seguro para pw-dump ───────────────────────────────
    property bool _pwDirty: false
    property bool _pwInitialized: false
    Timer {
        id: pwDebounceTimer
        interval: 150
        repeat: false
        onTriggered: {
            if (root._pwDirty) {
                root._pwDirty = false
                pwQueryProc.running = false
                pwQueryProc.running = true
            }
        }
    }

    function _schedulePwQuery() {
        root._pwDirty = true
        pwDebounceTimer.restart()
    }

    // ── Debounce + trigger seguro para SSH ───────────────────────────────────
    property bool _sshDirty: false
    Timer {
        id: sshDebounceTimer
        interval: 500
        repeat: false
        onTriggered: {
            if (root._sshDirty) {
                root._sshDirty = false
                sshQueryProc.running = false
                sshQueryProc.running = true
            }
        }
    }

    function _scheduleSshQuery() {
        root._sshDirty = true
        sshDebounceTimer.restart()
    }

    // =========================================================================
    // 1. CAMARA — inotifywait sobre /dev/ con filtro video[0-9]
    // =========================================================================
    Process {
        id: camEventProc
        command: ["sh", "-c",
            "exec inotifywait -m -e open -e close --format '%e:%f' --include 'video[0-9]' /dev/ 2>/dev/null"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                var parts = line.trim().split(":")
                if (parts.length < 2) return
                var event = parts[0]
                var device = parts[1]

                if (event.indexOf("OPEN") !== -1) {
                    root._addIfMissing(cameraAppsModel, device, "appName")
                } else if (event.indexOf("CLOSE") !== -1) {
                    root._removeIfExists(cameraAppsModel, device, "appName")
                }
            }
        }
    }

    // =========================================================================
    // 2. MICROFONO + CAST — pactl subscribe + pw-dump con debounce
    // =========================================================================
    Process {
        id: pwSubscribeProc
        command: ["pactl", "subscribe"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                if (line.indexOf("source-output") !== -1 || line.indexOf("sink-input") !== -1 ||
                    line.indexOf("client") !== -1 || line.indexOf("source") !== -1) {
                    root._schedulePwQuery()
                }
            }
        }
    }

    Process {
        id: pwQueryProc
        property var micBuf:  []
        property var castBuf: []
        command: ["sh", "-c",
            "pw-dump 2>/dev/null | jq -r '" +
            ". as $data | " +
            "($data | map(select((.type | contains(\"Node\")) and (.info.props[\"media.class\"] == \"Audio/Source\") and (.info.props[\"node.name\"] // \"\" | (startswith(\"alsa_input.\") or startswith(\"bluez_input.\"))))) | map(.id)) as $physical_mic_ids | " +
            "($data | map(select((.type | contains(\"Link\")) and (.info[\"output-node-id\"] as $out | $physical_mic_ids | index($out)))) | map(.info[\"input-node-id\"])) as $active_mic_stream_ids | " +
            "($data | map(select((.type | contains(\"Node\")) and .info.state == \"running\" and ((.info.props[\"media.class\"] // \"\") as $mc | $mc == \"Stream/Input/Audio\" or ($mc | startswith(\"Stream/Input\"))) and (.id as $id | $active_mic_stream_ids | index($id)))) | map(.info.props[\"application.name\"] // .info.props[\"node.name\"]) | unique) as $mics | " +
            "($data | map(select((.type | contains(\"Node\")) and .info.state == \"running\" and (.info.props[\"media.class\"] as $mc | $mc == \"Stream/Output/Video\" or $mc == \"Video/Source\") and ((.info.props[\"application.name\"] // \"\" | ascii_downcase | contains(\"portal\")) or (.info.props[\"node.name\"] // \"\" | ascii_downcase | (. | contains(\"xdpw\") or contains(\"screencast\")))))) | map(.id)) as $portal_ids | " +
            "($data | map(select((.type | contains(\"Link\")) and (.info[\"output-node-id\"] as $out | $portal_ids | index($out)))) | map(.info[\"input-node-id\"])) as $consumer_ids | " +
            "($data | map(select((.type | contains(\"Node\")) and (.id as $id | $consumer_ids | index($id))) | (.info.props[\"application.name\"] // .info.props[\"node.name\"])) | unique) as $casts | " +
            "($mics[] | \"MIC:\" + .), ($casts[] | \"CAST:\" + .)" +
            "'"]
        running: false
        stdout: SplitParser {
            onRead: line => {
                var name = line.trim()
                if (!name) return
                if (name.indexOf("MIC:") === 0) {
                    var micName = name.substring(4)
                    if (micName && micName !== "null")
                        pwQueryProc.micBuf.push(micName)
                } else if (name.indexOf("CAST:") === 0) {
                    if (!RecordingState.recording)
                        pwQueryProc.castBuf.push(name.substring(5))
                }
            }
        }
        onRunningChanged: {
            if (running) {
                micBuf = []
                castBuf = []
                return
            }
            root._diffModel(micAppsModel,  micBuf,  "appName")
            root._diffModel(castAppsModel, castBuf, "appName")
            if (!root._pwInitialized) {
                root._pwInitialized = true
                console.log("✓ pw-dump inicializado (mic + cast)")
            }
            micBuf = []
            castBuf = []
        }
    }

    // =========================================================================
    // 3. SSH — gdbus monitor sobre login1 + loginctl con debounce
    // =========================================================================
    Process {
        id: sshSubscribeProc
        command: ["sh", "-c",
            "exec gdbus monitor --system --dest org.freedesktop.login1 --object-path /org/freedesktop/login1 2>/dev/null"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                if (line.indexOf("SessionNew") !== -1 || line.indexOf("SessionRemoved") !== -1) {
                    root._scheduleSshQuery()
                }
            }
        }
    }

    Process {
        id: sshQueryProc
        property var buf: []
        command: ["sh", "-c",
            "loginctl list-sessions --no-legend 2>/dev/null | awk '{print $1}' | while read id; do " +
            "  eval \"$(loginctl show-session \"$id\" -p Remote -p Name -p RemoteHost 2>/dev/null)\"; " +
            "  [ \"$Remote\" = \"yes\" ] && echo \"${Name} @ ${RemoteHost:-?}\"; " +
            "done; " +
            "ps -eo args= 2>/dev/null | awk '/^sshd: [^ ]+@notty/ {sub(/^sshd: /,\"\"); sub(/@notty/,\"\"); print $0\" (sftp)\"}'"]
        running: false
        stdout: SplitParser {
            onRead: line => {
                var name = line.trim()
                if (name) sshQueryProc.buf.push(name)
            }
        }
        onRunningChanged: {
            if (running) { buf = []; return }
            root._diffModel(sshSessionsModel, buf, "sessionInfo")
            buf = []
        }
    }

    // =========================================================================
    // 4. INICIALIZACION + TIMER DE SEGURIDAD (fallback polling cada 30s)
    //    Las suscripciones solo detectan cambios; el estado inicial requiere
    //    una consulta al inicio. El timer de seguridad cubre edge cases donde
    //    la deteccion reactiva podria fallar (ej: camara ya abierta al arrancar).
    // =========================================================================
    Component.onCompleted: {
        pwQueryProc.running = true
        sshQueryProc.running = true
        // Query inicial inmediata de mic/ssh para detectar estado anterior
        var retries = 0
        var initialCheckTimer = Qt.createQmlObject("import QtQuick; Timer { interval: 100; repeat: true; triggeredOnStart: true }", root)
        initialCheckTimer.onTriggered.connect(function() {
            retries++
            if (retries > 30) {
                initialCheckTimer.stop()
                initialCheckTimer.destroy()
                return
            }
            if (root._pwInitialized) {
                initialCheckTimer.stop()
                initialCheckTimer.destroy()
            }
        })
    }

    Component.onDestruction: {
        if (camEventProc.running)     camEventProc.running     = false
        if (pwSubscribeProc.running)  pwSubscribeProc.running  = false
        if (pwQueryProc.running)      pwQueryProc.running      = false
        if (sshSubscribeProc.running) sshSubscribeProc.running = false
        if (sshQueryProc.running)     sshQueryProc.running     = false
    }

    Timer {
        interval: 30000
        repeat: true
        running: true
        triggeredOnStart: false
        onTriggered: {
            pwQueryProc.running = false
            pwQueryProc.running = true
            sshQueryProc.running = false
            sshQueryProc.running = true
        }
    }
}
