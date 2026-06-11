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

    // ── Micrófono ─────────────────────────────────────────────────────────────
    Process {
        id: micProc
        property var buf: []
        command: ["sh", "-c",
            "pw-dump 2>/dev/null | python3 -c \"\n" +
            "import json,sys\n" +
            "data=json.load(sys.stdin)\n" +
            "seen=set()\n" +
            "for n in data:\n" +
            "    if 'Node' not in n.get('type',''):continue\n" +
            "    info=n.get('info',{})\n" +
            "    props=info.get('props',{})\n" +
            "    mc=props.get('media.class','')\n" +
            "    if info.get('state','')!='running' or mc!='Stream/Input/Audio':continue\n" +
            "    if str(props.get('stream.capture.sink','')).lower() in ('true','1'):continue\n" +
            "    app=props.get('application.name','') or props.get('node.name','')\n" +
            "    if app and app not in seen:\n" +
            "        seen.add(app)\n" +
            "        print(app)\n" +
            "\""]
        running: false
        stdout: SplitParser {
            onRead: (line) => {
                var name = line.trim()
                if (name) micProc.buf.push(name)
            }
        }
        onRunningChanged: {
            if (running) { buf = []; return }
            root._diffModel(micAppsModel, buf, "appName")
            buf = []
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

    // ── Cast (xdg-desktop-portal screencast) ─────────────────────────────────
    Process {
        id: castProc
        property var buf: []
        command: ["sh", "-c",
            "pid=$(cat \"${XDG_RUNTIME_DIR:-/dev/shm}/rec-pid\" 2>/dev/null); " +
            "if [ -n \"$pid\" ] && kill -0 \"$pid\" 2>/dev/null; then exit 0; fi; " +
            "pw-dump 2>/dev/null | python3 -c \"\n" +
            "import json,sys\n" +
            "data=json.load(sys.stdin)\n" +
            "portal_ids=set()\n" +
            "for n in data:\n" +
            "    if 'Node' not in n.get('type',''):continue\n" +
            "    info=n.get('info',{})\n" +
            "    if info.get('state','')!='running':continue\n" +
            "    props=info.get('props',{})\n" +
            "    mc=props.get('media.class','')\n" +
            "    if mc not in ('Stream/Output/Video','Video/Source'):continue\n" +
            "    app=(props.get('application.name','') or '').lower()\n" +
            "    node=(props.get('node.name','') or '').lower()\n" +
            "    if 'portal' in app or 'xdpw' in node or 'screencast' in node:\n" +
            "        portal_ids.add(n['id'])\n" +
            "consumer_ids=set()\n" +
            "for l in data:\n" +
            "    if 'Link' not in l.get('type',''):continue\n" +
            "    info=l.get('info',{})\n" +
            "    if info.get('output-node-id') in portal_ids:\n" +
            "        consumer_ids.add(info.get('input-node-id'))\n" +
            "seen=set()\n" +
            "for n in data:\n" +
            "    if 'Node' not in n.get('type',''):continue\n" +
            "    if n.get('id') not in consumer_ids:continue\n" +
            "    info=n.get('info',{})\n" +
            "    props=info.get('props',{})\n" +
            "    app=props.get('application.name','') or props.get('node.name','')\n" +
            "    if app and app not in seen:\n" +
            "        seen.add(app)\n" +
            "        print(app)\n" +
            "\""]
        running: false
        stdout: SplitParser {
            onRead: (line) => {
                var name = line.trim()
                if (name) castProc.buf.push(name)
            }
        }
        onRunningChanged: {
            if (running) { buf = []; return }
            root._diffModel(castAppsModel, buf, "appName")
            buf = []
        }
    }

    // ── Timer único: dispara los 4 procesos cada 3 s ─────────────────────────
    Timer {
        interval: 3000
        repeat:   true
        running:  true
        triggeredOnStart: true
        onTriggered: {
            if (!camProc.running)  camProc.running  = true
            if (!micProc.running)  micProc.running  = true
            if (!sshProc.running)  sshProc.running  = true
            if (!castProc.running) castProc.running = true
        }
    }
}
