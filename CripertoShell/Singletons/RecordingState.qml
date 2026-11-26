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
import CripertoShell 1.0
Singleton {
    id: root

    // Rutas
    readonly property string homeDir:    Quickshell.env("HOME")
    readonly property string scriptPath: homeDir + "/.config/hypr/scripts/record-screen.sh"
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
    property var supportedVideoCodecs: ["libx264"]
    property var supportedGsrCodecs: ["auto"]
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
            "[ -f \"$HOME/.config/user-dirs.dirs\" ] && source \"$HOME/.config/user-dirs.dirs\"; " +
            "dir=\"$1\"; " +
            "if [ -z \"$dir\" ]; then " +
            "  d=\"$(xdg-user-dir VIDEOS 2>/dev/null)\"; " +
            "  [ -z \"$d\" ] && d=\"$HOME/Videos\"; " +
            "  dir=\"$d/screenrecord\"; " +
            "fi; " +
            "if [[ \"$dir\" == \"~\"* ]]; then " +
            "  dir=\"${dir/#\\~/$HOME}\"; " +
            "fi; " +
            "dir=$(eval \"echo \\\"$dir\\\"\"); " +
            "mkdir -p \"$dir\"; " +
            "printf '%s' \"$dir\"",
            "bash",
            RecordingConfig.outputDir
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
        target: RecordingConfig
        function onOutputDirChanged() {
            resolveDirProc.running = false
            resolveDirProc.running = true
        }
    }

    // Detectar codecs de video soportados (wf-recorder + gpu-screen-recorder)
    // Los resultados se cachean en ~/.cache/quickshell/codecs_cache.txt para evitar
    // ejecutar 8+ pruebas pesadas de ffmpeg en cada arranque y reload.
    Process {
        id: detectCodecsProc
        command: [
            "bash", "-c",
            "cache_file=\"$HOME/.cache/quickshell/codecs_cache.txt\"; " +
            "if [ -s \"$cache_file\" ]; then cat \"$cache_file\"; exit 0; fi; " +
            "mkdir -p \"$HOME/.cache/quickshell\"; " +
            "check_codec() {\n" +
            "    local codec=\"$1\"\n" +
            "    if [[ \"$codec\" == *_vaapi ]]; then\n" +
            "        ffmpeg -y -f lavfi -i color=c=black:s=192x192 -frames:v 1 -init_hw_device vaapi=va:/dev/dri/renderD128 -filter_hw_device va -vf format=nv12,hwupload -c:v \"$codec\" -f null - &>/dev/null\n" +
            "    elif [[ \"$codec\" == *_nvenc ]]; then\n" +
            "        ffmpeg -y -f lavfi -i color=c=black:s=192x192 -frames:v 1 -c:v \"$codec\" -f null - &>/dev/null\n" +
            "    elif [[ \"$codec\" == *_vulkan ]]; then\n" +
            "        ffmpeg -y -f lavfi -i color=c=black:s=192x192 -frames:v 1 -init_hw_device vulkan=vk -filter_hw_device vk -vf format=nv12,hwupload -c:v \"$codec\" -f null - &>/dev/null\n" +
            "    else\n" +
            "        ffmpeg -y -f lavfi -i color=c=black:s=192x192 -frames:v 1 -c:v \"$codec\" -f null - &>/dev/null\n" +
            "    fi\n" +
            "}\n" +
            "supported_wf=\"\"\n" +
            "for codec in h264_vaapi hevc_vaapi av1_vaapi libx264 libx265; do\n" +
            "    if check_codec \"$codec\"; then\n" +
            "        [ -n \"$supported_wf\" ] && supported_wf=\"$supported_wf,$codec\" || supported_wf=\"$codec\"\n" +
            "    fi\n" +
            "done\n" +
            "supported_gsr=\"auto,vp8,vp9\"\n" +
            "has_hevc=0; has_av1=0\n" +
            "check_codec h264_vaapi && supported_gsr=\"$supported_gsr,h264\"\n" +
            "check_codec hevc_vaapi && { supported_gsr=\"$supported_gsr,hevc\"; has_hevc=1; }\n" +
            "check_codec av1_vaapi  && { supported_gsr=\"$supported_gsr,av1\"; has_av1=1; }\n" +
            "check_codec h264_nvenc && supported_gsr=\"$supported_gsr,h264_nvidia\"\n" +
            "check_codec hevc_nvenc && { supported_gsr=\"$supported_gsr,hevc_nvidia\"; has_hevc=1; }\n" +
            "check_codec av1_nvenc  && { supported_gsr=\"$supported_gsr,av1_nvidia\"; has_av1=1; }\n" +
            "check_codec h264_vulkan && supported_gsr=\"$supported_gsr,h264_vulkan\"\n" +
            "check_codec hevc_vulkan && { supported_gsr=\"$supported_gsr,hevc_vulkan\"; has_hevc=1; }\n" +
            "check_codec av1_vulkan  && { supported_gsr=\"$supported_gsr,av1_vulkan\"; has_av1=1; }\n" +
            "[ $has_hevc -eq 1 ] && supported_gsr=\"$supported_gsr,hevc_hdr,hevc_10bit\"\n" +
            "[ $has_av1 -eq 1 ] && supported_gsr=\"$supported_gsr,av1_hdr,av1_10bit\"\n" +
            "res=\"${supported_wf};${supported_gsr}\"\n" +
            "printf '%s' \"$res\" > \"$cache_file.tmp\" && mv -f \"$cache_file.tmp\" \"$cache_file\"\n" +
            "printf '%s' \"$res\""
        ]
        running: true
        stdout: SplitParser {
            onRead: line => {
                var s = line.trim()
                if (s.length > 0) {
                    var parts = s.split(";")
                    if (parts.length >= 1 && parts[0].length > 0) {
                        root.supportedVideoCodecs = parts[0].split(",")
                    }
                    if (parts.length >= 2 && parts[1].length > 0) {
                        root.supportedGsrCodecs = parts[1].split(",")
                    }
                }
            }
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

    // Detectar si gpu-screen-recorder está instalado
    Process {
        id: detectGsrProc
        command: ["/bin/sh", "-c", "command -v \"$1\" >/dev/null 2>&1", "_", "gpu-screen-recorder"]
        running: true
        onExited: (exitCode, exitStatus) => {
            root.hasGpuScreenRecorder = (exitCode === 0)
        }
    }

    // Detectar si wf-recorder está instalado
    Process {
        id: detectWfProc
        command: ["/bin/sh", "-c", "command -v \"$1\" >/dev/null 2>&1", "_", "wf-recorder"]
        running: true
        onExited: (exitCode, exitStatus) => {
            root.hasWfRecorder = (exitCode === 0)
        }
    }

    // Detectar FPS del monitor enfocado (Reactivo y Nativo - Cero Subprocesos)
    readonly property int monitorFps: {
        var displays = DisplaysState.monitors || [];
        for (var i = 0; i < displays.length; i++) {
            if (displays[i].focused && displays[i].refresh > 0)
                return Math.round(displays[i].refresh);
        }
        if (displays.length > 0 && displays[0].refresh > 0)
            return Math.round(displays[0].refresh);
        return 60;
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
    Component.onCompleted: statusReadProc.running = true

    // Limpieza al destruir el singleton (evita orfanatos en soft-reload)
    // Quickshell no mata los Process{running:true} al recargar el singleton,
    // solo reemplaza la instancia. Detenemos explicitamente los watchers
    // persistentes para que no queden colgados como hijos del PID padre.
    Component.onDestruction: {
        if (statusWatcherProc.running)  statusWatcherProc.running  = false
        if (detectScriptProc.running)   detectScriptProc.running   = false
        if (detectGsrProc.running)      detectGsrProc.running      = false
        if (detectWfProc.running)       detectWfProc.running       = false
        if (resolveDirProc.running)     resolveDirProc.running     = false
        if (detectCodecsProc.running)   detectCodecsProc.running   = false
        if (statusReadProc.running)     statusReadProc.running     = false
        if (startProc.running)          startProc.running          = false
    }

    Timer {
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
