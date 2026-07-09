// ─────────────────────────────────────────────────────────────────────────────
// PrivacyState.qml  —  Singleton de estado de privacidad
//
// Centraliza polling de mic/cam/ssh/screencast para que MainPanel
// (píldora indicadora) y PrivacyApplet (popup con detalle) compartan
// la misma fuente. Antes había dos sets de procesos polling en paralelo.
//
// Polling cada 3 s. Cada Process emite nombres de apps/sesiones; los
// flags (cameraActive, micActive, etc.) se derivan del count del modelo.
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
    // Suprimir cast cuando ya hay grabación propia (tiene su propia píldora)
    readonly property bool castActive:     castActiveRaw && !RecordingState.recording

    readonly property int iconCount: (micActive ? 1 : 0)
                                   + (cameraActive ? 1 : 0)
                                   + (sshActive ? 1 : 0)
                                   + (castActive ? 1 : 0)

    // ── Diff helper: actualiza ListModel sin clearearlo (anti-parpadeo) ──────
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

    // ── Cámara ────────────────────────────────────────────────────────────────
    Process {
        id: camProc
        property var buf: []
        command: ["sh", "-c",
            "lsof -F c /dev/video0 /dev/video1 /dev/video2 2>/dev/null " +
            "| grep '^c' | sed 's/^c//' | sort -u"]
        running: false
        stdout: SplitParser {
            onRead: (line) => {
                var name = line.trim()
                if (name) camProc.buf.push(name)
            }
        }
        onRunningChanged: {
            if (running) { buf = []; return }
            root._diffModel(cameraAppsModel, buf, "appName")
            buf = []
        }
    }

    // ── Micrófono + Cast (compartido): un solo pw-dump | jq ────────────────────
    // Antes había dos procesos (`micProc` y `castProc`) que ejecutaban `pw-dump`
    // por separado cada 10 s. Ahora un único `pwCombinedProc` corre una sola
    // invocación de `pw-dump` con un jq que etiqueta líneas "MIC:app" y
    // "CAST:app". El parser QML reparte al buffer correspondiente.
    //
    // Supresión de cast durante grabación propia: si RecordingState.recording,
    // las líneas CAST: se descartan en el parser (igual que el `exit 0` del
    // castProc original), vaciando castAppsModel en el siguiente diff.
    Process {
        id: pwCombinedProc
        property var micBuf:  []
        property var castBuf: []
        command: ["sh", "-c",
            "pw-dump 2>/dev/null | jq -r '" +
            ". as $data | " +
            "($data | map(select((.type | contains(\"Node\")) and .info.state == \"running\" and .info.props[\"media.class\"] == \"Stream/Input/Audio\" and (.info.props[\"stream.capture.sink\"] == null or ((.info.props[\"stream.capture.sink\"] | tostring | ascii_downcase) | (. != \"true\" and . != \"1\")))) | (.info.props[\"application.name\"] // .info.props[\"node.name\"])) | unique[] | \"MIC:\" + .) as $mic | " +
            "($data | map(select((.type | contains(\"Node\")) and .info.state == \"running\" and (.info.props[\"media.class\"] as $mc | $mc == \"Stream/Output/Video\" or $mc == \"Video/Source\") and ((.info.props[\"application.name\"] // \"\" | ascii_downcase | contains(\"portal\")) or (.info.props[\"node.name\"] // \"\" | ascii_downcase | (. | contains(\"xdpw\") or contains(\"screencast\")))))) | map(.id)) as $portal_ids | " +
            "($data | map(select((.type | contains(\"Link\")) and (.info[\"output-node-id\"] as $out | $portal_ids | index($out)))) | map(.info[\"input-node-id\"])) as $consumer_ids | " +
            "($data | map(select((.type | contains(\"Node\")) and (.id as $id | $consumer_ids | index($id))) | (.info.props[\"application.name\"] // .info.props[\"node.name\"])) | unique[] | \"CAST:\" + .) as $cast | " +
            "$mic, $cast" +
            "'"]
        running: false
        stdout: SplitParser {
            onRead: (line) => {
                var name = line.trim()
                if (!name) return
                if (name.indexOf("MIC:") === 0) {
                    pwCombinedProc.micBuf.push(name.substring(4))
                } else if (name.indexOf("CAST:") === 0) {
                    if (!RecordingState.recording)
                        pwCombinedProc.castBuf.push(name.substring(5))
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
            micBuf = []
            castBuf = []
        }
    }

    // ── SSH ───────────────────────────────────────────────────────────────────
    Process {
        id: sshProc
        property var buf: []
        command: ["sh", "-c",
            "loginctl list-sessions --no-legend 2>/dev/null | awk '{print $1}' | while read id; do " +
            "  eval \"$(loginctl show-session \"$id\" -p Remote -p Name -p RemoteHost 2>/dev/null)\"; " +
            "  [ \"$Remote\" = \"yes\" ] && echo \"${Name} @ ${RemoteHost:-?}\"; " +
            "done; " +
            "ps -eo args= 2>/dev/null | awk '/^sshd: [^ ]+@notty/ {sub(/^sshd: /,\"\"); sub(/@notty/,\"\"); print $0\" (sftp)\"}'"]
        running: false
        stdout: SplitParser {
            onRead: (line) => {
                var name = line.trim()
                if (name) sshProc.buf.push(name)
            }
        }
        onRunningChanged: {
            if (running) { buf = []; return }
            root._diffModel(sshSessionsModel, buf, "sessionInfo")
            buf = []
        }
    }

    // ── Timer único: dispara los 3 procesos cada 15 s ────────────────────────
    // Antes 10 s + 4 procesos (lsof + 2× pw-dump + loginctl/ps). Ahora 15 s +
    // 3 procesos (lsof + 1× pw-dump compartido + loginctl/ps). La privacidad
    // no requiere granularidad de 10 s; 15 s es suficiente y reduce ~33% del
    // coste periódico de CPU, sumado al ahorro de un pw-dump por ciclo.
    Timer {
        interval: 15000
        repeat:   true
        running:  true
        triggeredOnStart: true
        onTriggered: {
            if (!camProc.running)        camProc.running        = true
            if (!pwCombinedProc.running) pwCombinedProc.running = true
            if (!sshProc.running)        sshProc.running        = true
        }
    }
}
