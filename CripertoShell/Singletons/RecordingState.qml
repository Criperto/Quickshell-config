// RecordingState.qml — Singleton de estado de grabación de pantalla
//
// Centraliza vigilancia reactiva (inotifywait sobre el directorio) de
// rec-{status,pid} para que MainPanel, RecordingApplet y RecordingMenu
// compartan la misma fuente de datos.
//
// Vigila el DIRECTORIO (no los inodos) para sobrevivir a rm/recreate.
// Provee start/stop/togglePause para disparar el script de grabación.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import CripertoShell 1.0
Singleton {
    id: root

    // Rutas
    readonly property string homeDir:    Quickshell.env("HOME")
    readonly property string scriptPath: (Quickshell.env("XDG_CONFIG_HOME") || (homeDir + "/.config")) + "/hypr/scripts/record-screen.sh"
    readonly property string statusFile: (Quickshell.env("XDG_RUNTIME_DIR") || "/dev/shm") + "/rec-status"
    readonly property string pidFile:    (Quickshell.env("XDG_RUNTIME_DIR") || "/dev/shm") + "/rec-pid"

    // Estado
    property bool recording:      false
    property bool paused:         false
    property int  startTimestamp: 0
    property int  pausedAcc:      0
    property int  pausedSince:    0
    property int  elapsed:        0

    // Flags de la grabación actual (extraídos del status file)
    property bool noAudio:     false
    property bool useMic:      false
    property bool highQuality: false

    // Carpeta destino (resuelta una vez al cargar)
    property string outputDir: ""

    // Codecs de video soportados por el sistema
    property var supportedVideoCodecs: ["auto", "libx264"]
    property var supportedGsrCodecs: ["auto"]
    property bool isVm: false
    property bool hasGpuScreenRecorder: false
    property bool hasWfRecorder: false
    property bool scriptAvailable: false

    function computeElapsed() {
        var now = Math.floor(Date.now() / 1000)
        if (paused)
            return Math.max(0, (pausedSince || now) - startTimestamp - pausedAcc)
        return Math.max(0, now - startTimestamp - pausedAcc)
    }

    readonly property string elapsedFormatted: {
        var total = elapsed
        var h = Math.floor(total / 3600)
        var m = Math.floor((total % 3600) / 60)
        var s = total % 60
        function pad(n) { return (n < 10 ? "0" : "") + n }
        if (h > 0) return pad(h) + ":" + pad(m) + ":" + pad(s)
        return pad(m) + ":" + pad(s)
    }

    // API pública
    function start(opts) {
        if (startProc.running || outputDir.length === 0) return
        if (!scriptAvailable) {
            console.warn("[RecordingState] record-screen.sh no encontrado:", scriptPath)
            return
        }
        var hq  = opts && opts.highQuality !== undefined ? opts.highQuality : RecordingConfig.highQuality
        var na  = opts && opts.noAudio     !== undefined ? opts.noAudio     : RecordingConfig.noAudio
        var mic = opts && opts.useMic      !== undefined ? opts.useMic      : RecordingConfig.useMic
        var flags = []
        if (hq)  flags.push("-high")
        if (na)  flags.push("-na")
        if (mic) flags.push("-mic")
        startProc.command = [
            "bash", "-c",
            "script=\"$1\"; outdir=\"$2\"; shift 2; " +
            "if [ ! -f \"$script\" ]; then exit 127; fi; " +
            "setsid bash -c 'exec -a record-screen.sh bash \"$0\" \"$@\"' \"$script\" -o \"$outdir\" \"$@\" >/dev/null 2>&1 &",
            "_", scriptPath, outputDir
        ].concat(flags)
        startProc.running = true
    }

    function stop() {
        if (!scriptAvailable) {
            console.warn("[RecordingState] record-screen.sh no encontrado:", scriptPath)
            return
        }
        Quickshell.execDetached([
            "bash", "-c",
            "pid=$(cat \"$1\" 2>/dev/null); [ -n \"$pid\" ] && kill -TERM \"$pid\" 2>/dev/null || true",
            "_", root.pidFile
        ])
    }

    function togglePause() {
        Quickshell.execDetached([
            "bash", "-c",
            "pid=$(cat \"$1\" 2>/dev/null); [ -n \"$pid\" ] && kill -USR1 \"$pid\" 2>/dev/null || true",
            "_", root.pidFile
        ])
    }

    // Resolver carpeta destino
    Process {
        id: resolveDirProc
        command: [
            "bash", "-c",
            "cfg=\"${XDG_CONFIG_HOME:-$HOME/.config}\"; " +
            "[ -f \"$cfg/user-dirs.dirs\" ] && source \"$cfg/user-dirs.dirs\"; " +
            "dir=\"$1\"; " +
            "if [ -z \"$dir\" ]; then " +
            "  d=\"$(xdg-user-dir VIDEOS 2>/dev/null)\"; " +
            "  [ -z \"$d\" ] && d=\"$HOME/Videos\"; " +
            "  dir=\"$d/$2\"; " +
            "fi; " +
            "if [[ \"$dir\" == \"~\" || \"$dir\" == \"~/\"* ]]; then " +
            "  dir=\"${dir/#\\~/$HOME}\"; " +
            "fi; " +
            "dir=\"${dir//\\$HOME/$HOME}\"; dir=\"${dir//\\$\\{HOME\\}/$HOME}\"; " +
            "for var in XDG_VIDEOS_DIR XDG_DESKTOP_DIR XDG_DOCUMENTS_DIR XDG_DOWNLOAD_DIR XDG_MUSIC_DIR XDG_PICTURES_DIR XDG_PUBLICSHARE_DIR XDG_TEMPLATES_DIR; do " +
            "  val=\"${!var:-}\"; " +
            "  if [ -n \"$val\" ]; then " +
            "    dir=\"${dir//\\$$var/$val}\"; dir=\"${dir//\\$\\{$var\\}/$val}\"; " +
            "  fi; " +
            "done; " +
            "mkdir -p \"$dir\"; " +
            "printf '%s' \"$dir\"",
            "bash",
            RecordingConfig.outputDir,
            I18n.t("config.recording.default_recording_folder", "Screen recordings")
        ]
        running: true
        stdout: SplitParser {
            onRead: line => {
                var p = line.trim()
                if (p.length > 0) root.outputDir = p
            }
        }
    }

    Connections {
        target: I18n
        function on_AConfigChanged() {
            if (RecordingConfig.outputDir === "") {
                resolveDirProc.running = false
                resolveDirProc.running = true
            }
        }
    }

    Connections {
        target: RecordingConfig
        function onOutputDirChanged() {
            resolveDirProc.running = false
            resolveDirProc.running = true
        }
    }

    // Perfil autodetectado (GPU/VM/recorders/códecs) — mismo script que usa record-screen.sh.
    // El script cachea su resultado e invalida la cache si cambia el hardware o los binarios.
    property var detectedProfile: ({})
    readonly property string profileScript: ConfigIO.shellDir + "/scripts/runtime/detect-recording-profile.sh"
    property bool _profileForce: false

    function autoDetect(force) {
        root._profileForce = !!force
        if (detectProfileProc.running) detectProfileProc.running = false
        detectProfileProc.command = ["bash", root.profileScript].concat(force ? ["--refresh"] : [])
        detectProfileProc.running = true
    }

    Process {
        id: detectProfileProc
        property var _acc: ({})
        running: false
        stdout: SplitParser {
            onRead: line => {
                var i = line.indexOf("=")
                if (i > 0) detectProfileProc._acc[line.substring(0, i).trim()] = line.substring(i + 1).trim()
            }
        }
        onStarted: detectProfileProc._acc = ({})
        onExited: (exitCode, exitStatus) => {
            var p = detectProfileProc._acc
            if (exitCode !== 0 || !p.recorderNormal) {
                console.warn("[RecordingState] detect-recording-profile.sh falló, code:", exitCode)
                return
            }
            root.hasWfRecorder = p.hasWf === "1"
            root.hasGpuScreenRecorder = p.hasGsr === "1" && p.gsrUsable === "1"
            root.isVm = p.isVm === "1"
            var wf = p.wfCodecs ? p.wfCodecs.split(",") : ["libx264"]
            root.supportedVideoCodecs = ["auto"].concat(wf)
            root.supportedGsrCodecs = p.gsrCodecs ? p.gsrCodecs.split(",") : ["auto"]
            root.detectedProfile = p
            if (RecordingConfig.initialPending || root._profileForce)
                RecordingConfig.applyProfile(p)
            root._profileForce = false
        }
    }

    // Verificar que record-screen.sh existe
    Process {
        id: detectScriptProc
        command: ["/bin/sh", "-c", "[ -f \"$1\" ]", "_", root.scriptPath]
        running: true
        onExited: (exitCode, exitStatus) => {
            root.scriptAvailable = (exitCode === 0)
        }
    }

    // Detectar FPS del monitor enfocado (Reactivo y Nativo - Cero Subprocesos)
    readonly property int monitorFps: {
        var mon = Hyprland.focusedMonitor
        if (mon && mon.lastIpcObject && mon.lastIpcObject.refreshRate > 0)
            return Math.round(mon.lastIpcObject.refreshRate)
        return 60
    }

    // Vigilancia reactiva con inotifywait (sin polling)
    // Se vigila el DIRECTORIO (no los inodos) para detectar create/delete/move
    // cuando el script borra o recrea rec-pid/rec-status entre grabaciones.
    Process {
        id: statusWatcherProc
        command: ["sh", "-c",
            "d=$(dirname '" + root.pidFile + "'); " +
            "mkdir -p \"$d\" 2>/dev/null; " +
            "exec inotifywait -m -q " +
            "-e close_write,create,delete,moved_to,moved_from " +
            "--include 'rec-' --format '%e' \"$d\""
        ]
        running: true
        stdout: SplitParser {
            onRead: line => {
                if (!statusReadProc.running) statusReadProc.running = true
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 127 || exitCode === 126) {
                console.warn("[RecordingState] inotifywait no encontrado (code=" + exitCode + ")")
                if (typeof DependencyService !== "undefined")
                    DependencyService.reportMissing("inotifywait", "Screen Recording")
            } else if (exitCode !== 0) {
                console.warn("[RecordingState] statusWatcherProc salió con código:", exitCode)
            }
        }
    }

    // Parseador de estado (triggered por inotifywait o arranque)
    Process {
        id: statusReadProc
        command: [
            "bash", "-c",
            "pid=$(cat '" + root.pidFile + "' 2>/dev/null); " +
            "if [ -n \"$pid\" ] && kill -0 \"$pid\" 2>/dev/null; then " +
            "  grep -o 'STATUS:[^[:space:]]*' '" + root.statusFile + "' 2>/dev/null | tail -1; " +
            "else " +
            "  echo STATUS:stopped; " +
            "fi"
        ]
        running: false
        stdout: SplitParser {
            onRead: line => {
                var l = line.trim()
                if (l.startsWith("STATUS:recording:") || l.startsWith("STATUS:paused:")) {
                    var parts   = l.split(":")
                    var state   = parts[1]
                    var ts      = parseInt(parts[2])
                    var started = NaN, pAcc = 0, pSince = 0
                    for (var i = 3; i < parts.length; i++) {
                        var kv = parts[i].split("=")
                        if      (kv[0] === "na")           root.noAudio     = (kv[1] === "1")
                        else if (kv[0] === "mic")          root.useMic      = (kv[1] === "1")
                        else if (kv[0] === "hq")           root.highQuality = (kv[1] === "1")
                        else if (kv[0] === "high")         root.highQuality = (kv[1] === "1")
                        else if (kv[0] === "started")      started = parseInt(kv[1])
                        else if (kv[0] === "paused_acc")   pAcc    = parseInt(kv[1]) || 0
                        else if (kv[0] === "paused_since") pSince  = parseInt(kv[1]) || 0
                    }
                    var baseTs = !isNaN(started) ? started : ts
                    if (!isNaN(baseTs)) {
                        root.startTimestamp = baseTs
                        root.pausedAcc      = pAcc
                        root.pausedSince    = (state === "paused") ? pSince : 0
                        root.recording      = true
                        root.paused         = (state === "paused")
                        root.elapsed        = root.computeElapsed()
                    }
                } else if (l === "STATUS:stopped") {
                    if (root.recording) {
                        root.recording   = false
                        root.paused      = false
                        root.pausedAcc   = 0
                        root.pausedSince = 0
                        root.elapsed     = 0
                    }
                }
            }
        }
    }

    // Carga inicial (por si hay una grabación activa al arrancar el shell)
    Component.onCompleted: {
        statusReadProc.running = true
        root.autoDetect(false)
    }

    // Limpieza al destruir el singleton (evita orfanatos en soft-reload)
    // Quickshell no mata los Process{running:true} al recargar el singleton,
    // solo reemplaza la instancia. Detenemos explicitamente los watchers
    // persistentes para que no queden colgados como hijos del PID padre.
    Component.onDestruction: {
        elapsedTimer.stop()
        if (statusWatcherProc.running)  statusWatcherProc.running  = false
        if (detectScriptProc.running)   detectScriptProc.running   = false
        if (resolveDirProc.running)     resolveDirProc.running     = false
        if (detectProfileProc.running)  detectProfileProc.running  = false
        if (statusReadProc.running)     statusReadProc.running     = false
        if (startProc.running)          startProc.running          = false
    }

    Timer {
        id: elapsedTimer
        interval: 1000
        repeat:   true
        running:  root.recording && !root.paused
        triggeredOnStart: true
        onTriggered: root.elapsed = root.computeElapsed()
    }

    // Procesos de control
    Process {
        id: startProc
        running: false
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 127) {
                root.scriptAvailable = false
                console.warn("[RecordingState] record-screen.sh no encontrado:", root.scriptPath)
            } else if (exitCode !== 0) {
                console.warn("[RecordingState] startProc falló, code:", exitCode)
            }
        }
    }
}
