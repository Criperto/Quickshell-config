import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import quickshell 1.0

Item {
    id: recordMenu
    signal overlayCloseRequested()

    // ── Metadata ────
    readonly property string menuIcon:  "screen-record"
    readonly property string menuLabel: I18n.t("gameoverlay.recording.menu_label", "Grabación")

    // ── Rutas ────
    readonly property string homeDir:    Theme.homeDir
    readonly property string scriptPath: homeDir + "/.config/hypr/scripts/record-screen.sh"
    property string          outputDir:  RecordingState.outputDir
    readonly property string thumbDir:   homeDir + "/.cache/qs-rec-thumbs"
    // Ahora los gestiona el .sh (sin prefijo qs-)
    readonly property string statusFile: (Quickshell.env("XDG_RUNTIME_DIR") || "/dev/shm") + "/rec-status"
    readonly property string pidFile:    (Quickshell.env("XDG_RUNTIME_DIR") || "/dev/shm") + "/rec-pid"

    // ── Estado ────
    readonly property bool recording:      RecordingState.recording
    readonly property bool paused:         RecordingState.paused
    readonly property int  startTimestamp: RecordingState.startTimestamp
    readonly property int  pausedAcc:      RecordingState.pausedAcc
    readonly property int  pausedSince:    RecordingState.pausedSince
    readonly property int  elapsed:        RecordingState.elapsed
    property var  videoModel:     []
    property int  _refreshGen:    0

    // ── Toggles de flags ────
    property bool noAudio:     RecordingState.recording ? RecordingState.noAudio     : RecordingConfig.noAudio
    property bool useMic:      RecordingState.recording ? RecordingState.useMic      : RecordingConfig.useMic
    property bool highQuality: RecordingState.recording ? RecordingState.highQuality : RecordingConfig.highQuality

    onRecordingChanged: {
        if (!recording) {
            postStopTimer.restart()
        }
    }

    // ── Foco teclado: 0 grabar, 1 -high, 2 -na, 3 -mic, 4 folder, 5..N videos ────
    property int keyIndex: 0
    property bool inputFocused: true

    onKeyIndexChanged: {
        if (keyIndex > 4)
            videoList.positionViewAtIndex(keyIndex - 5, ListView.Contain)
    }

    Keys.onPressed: event => {
        var videoCount = recordMenu.videoModel.length
        var hasVideos  = videoCount > 0

        if (event.key === Qt.Key_Down) {
            if (keyIndex === -1) {
                // Botón pausa → fila high/na/mic
                keyIndex = 1
                event.accepted = true
            } else if (keyIndex === 0) {
                // Botón grabar → fila high/na/mic
                keyIndex = 1
            } else if (keyIndex === 1 || keyIndex === 2 || keyIndex === 3) {
                // Fila high/na/mic → botón abrir carpeta (4)
                keyIndex = 4
            } else if (keyIndex === 4) {
                // Botón abrir carpeta → primer video (5) o vuelve a grabar
                keyIndex = hasVideos ? 5 : 0
            } else {
                // Lista de videos → siguiente o wrap al inicio
                var next = keyIndex + 1
                keyIndex = (next < 5 + videoCount) ? next : 0
            }
            event.accepted = true

        } else if (event.key === Qt.Key_Up) {
            if (keyIndex === -1) {
                // Botón pausa → botón grabar
                keyIndex = 0
                event.accepted = true
            } else if (keyIndex === 0) {
                // Botón grabar → último video o botón abrir carpeta
                keyIndex = hasVideos ? (5 + videoCount - 1) : 4
            } else if (keyIndex === 1 || keyIndex === 2 || keyIndex === 3) {
                // Fila high/na/mic → botón grabar
                keyIndex = 0
            } else if (keyIndex === 4) {
                // Botón abrir carpeta → fila (high)
                keyIndex = 1
            } else if (keyIndex === 5) {
                // Primer video → botón abrir carpeta
                keyIndex = 4
            } else {
                keyIndex = keyIndex - 1
            }
            event.accepted = true

        } else if (event.key === Qt.Key_Right) {
            if (keyIndex === 0 && recordMenu.recording) {
                // Botón grabar → botón pausa (solo durante grabación)
                keyIndex = -1
                event.accepted = true
            } else if (keyIndex === 1 || keyIndex === 2) {
                keyIndex = keyIndex + 1
                event.accepted = true
            }
            // En cualquier otro índice: no aceptar → sube al padre

        } else if (event.key === Qt.Key_Left) {
            if (keyIndex === -1) {
                // Botón pausa → botón grabar
                keyIndex = 0
                event.accepted = true
            } else if (keyIndex === 2 || keyIndex === 3) {
                keyIndex = keyIndex - 1
                event.accepted = true
            }
            // En cualquier otro índice: no aceptar → sube al padre

        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Space) {
            if (keyIndex === -1) {
                RecordingState.togglePause()
            } else if (keyIndex === 0) {
                if (recordMenu.recording) {
                    RecordingState.stop()
                } else {
                    if (!RecordingState.recording && recordMenu.outputDir.length > 0) {
                        RecordingState.start({
                            highQuality: recordMenu.highQuality,
                            noAudio:     recordMenu.noAudio,
                            useMic:      recordMenu.useMic
                        })
                    }
                }
            } else if (keyIndex === 1) {
                if (!recordMenu.recording) RecordingConfig.highQuality = !RecordingConfig.highQuality
            } else if (keyIndex === 2) {
                if (!recordMenu.recording) RecordingConfig.noAudio = !RecordingConfig.noAudio
            } else if (keyIndex === 3) {
                if (!recordMenu.recording) RecordingConfig.useMic = !RecordingConfig.useMic
            } else if (keyIndex === 4) {
                openFolderProc.running = true
                recordMenu.overlayCloseRequested()
            } else {
                var vi = keyIndex - 5
                if (vi < recordMenu.videoModel.length) {
                    openVideoProc.videoPath = recordMenu.outputDir + "/" + recordMenu.videoModel[vi].name
                    openVideoProc.running   = true
                    recordMenu.overlayCloseRequested()
                }
            }
            event.accepted = true
        }
    }

    readonly property string elapsedFormatted: {
        var m = Math.floor(elapsed / 60)
        var s = elapsed % 60
        return (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s
    }

    onVisibleChanged: {
        if (visible) {
            refreshVideos();
        }
    }

    onOutputDirChanged: {
        refreshVideos();
    }

    function refreshVideos() {
        recordMenu.videoModel = [];
        recordMenu._refreshGen++;
        if (recordMenu.outputDir.length > 0) {
            listProc.running = false;
            listProc.running = true;
        }
    }

    // El estado y polling ahora se delegan completamente al singleton RecordingState.

    Timer {
        id:       postStopTimer
        interval: 1500
        repeat:   false
        onTriggered: {
            refreshVideos()
        }
    }

    // ── Iniciar grabación ────
    // El script ahora maneja status/pid files por sí mismo.
    // Los procesos de inicio, detención y pausa se delegan al singleton RecordingState.

    // ── Abrir video ────
    Process {
        id: openVideoProc
        property string videoPath: ""
        command: [
            "bash", "-c",
            "setsid xdg-open \"$1\" >/dev/null 2>&1 & " +
            "sleep 0.15; " +
            "LOCK=\"${XDG_RUNTIME_DIR:-/dev/shm}/qs-gameoverlay.lock\"; " +
            "pid=$(cat \"$LOCK\" 2>/dev/null); " +
            "[ -n \"$pid\" ] && kill -TERM \"$pid\" 2>/dev/null; " +
            "rm -f \"$LOCK\"",
            "bash", videoPath
        ]
        running: false
    }

    // ── Abrir carpeta en explorador de archivos ────
    Process {
        id: openFolderProc
        command: [
            "bash", "-c",
            "setsid xdg-open \"$1\" >/dev/null 2>&1 & " +
            "sleep 0.15; " +
            "LOCK=\"${XDG_RUNTIME_DIR:-/dev/shm}/qs-gameoverlay.lock\"; " +
            "pid=$(cat \"$LOCK\" 2>/dev/null); " +
            "[ -n \"$pid\" ] && kill -TERM \"$pid\" 2>/dev/null; " +
            "rm -f \"$LOCK\"",
            "bash", recordMenu.outputDir
        ]
        running: false
    }

    // ── Detectar grabación en curso al abrir ────
    // La detección de grabación al abrir se realiza mediante el estado global de RecordingState.

    // ── Listar videos ────
    Process {
        id: listProc
        command: [
            "bash", "-c",
            "TD='" + recordMenu.thumbDir + "'; OD='" + recordMenu.outputDir + "'; " +
            "mkdir -p \"$TD\"; " +
            "find \"$OD\" -maxdepth 1 \\( -name '*.mp4' -o -name '*.mkv' -o -name '*.webm' -o -name '*.mov' -o -name '*.avi' \\) -printf '%T@ %p\\n' 2>/dev/null " +
            "| sort -rn | head -10 " +
            "| while IFS=' ' read -r ts path; do " +
            "  name=$(basename \"$path\"); " +
            "  size=$(stat -c%s \"$path\" 2>/dev/null || echo 0); " +
            "  dur=$(ffprobe -v quiet -show_entries format=duration -of csv=p=0 \"$path\" 2>/dev/null || echo 0); " +
            "  dur=${dur%.*}; ts=${ts%.*}; " +
            "  thumb=\"$TD/${name}.jpg\"; " +
            "  [ ! -f \"$thumb\" ] && ffmpeg -y -ss 1 -i \"$path\" -vframes 1 -vf 'scale=120:-1' \"$thumb\" 2>/dev/null; " +
            "  printf '{\"name\":\"%s\",\"ts\":%s,\"dur\":%s,\"size\":%s}\\n' \"$name\" \"$ts\" \"$dur\" \"$size\"; " +
            "done"
        ]
        running: false
        stdout: SplitParser {
            onRead: line => {
                var gen = recordMenu._refreshGen
                try {
                    var v = JSON.parse(line.trim())
                    if (!v.name) return
                    if (gen !== recordMenu._refreshGen) return
                    var items = recordMenu.videoModel.slice()
                    items.push(v)
                    recordMenu.videoModel = items
                } catch(e) {}
            }
        }
    }

    Component.onCompleted: {
        refreshVideos()
    }

    // ── Helpers ────
    function fmtSize(bytes) {
        if (bytes < 1048576)    return Math.round(bytes / 1024) + " KB"
        if (bytes < 1073741824) return (bytes / 1048576).toFixed(1) + " MB"
        return (bytes / 1073741824).toFixed(2) + " GB"
    }

    function fmtDur(secs) {
        var m = Math.floor(secs / 60), s = secs % 60
        return (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s
    }

    function fmtDate(ts) {
        var d = new Date(ts * 1000)
        function pad(n) { return ("0" + n).slice(-2) }
        return pad(d.getDate()) + "/" + pad(d.getMonth() + 1) +
               "  " + pad(d.getHours()) + ":" + pad(d.getMinutes())
    }

    // ────
    // UI
    // ────

    Column {
        id: ctrlSection
        anchors {
            top:         parent.top
            left:        parent.left
            right:       parent.right
            topMargin:   32
            leftMargin:  20
            rightMargin: 20
        }
        spacing: 0

        Text {
            width:          parent.width
            text:           I18n.t("gameoverlay.recording.title", "Grabación de pantalla")
            color:          Theme.foreground
            font.family:    Theme.fontFamily
            font.pointSize: 14
            font.weight:    Font.DemiBold
            bottomPadding:  4
        }

        Row {
            spacing:       6
            bottomPadding: 20

            // Contenedor: dot rojo cuando recording, icono pause cuando paused
            Item {
                id:     statusIndicator
                width:  12; height: 12
                anchors.verticalCenter: parent.verticalCenter

                Rectangle {
                    id:     statusDot
                    anchors.centerIn: parent
                    width:  8; height: 8; radius: 4
                    visible: !recordMenu.paused
                    color:   recordMenu.recording ? "#ff3333" : Theme.muted
                    Behavior on color {
                        enabled: !GamemodeService.gamemodeActive
                         ColorAnimation { duration: 300 } }
                }

                Image {
                    id:           statusPauseIcon
                    anchors.fill: parent
                    source:       Theme.iconsPath + "pause.svg"
                    sourceSize:   Qt.size(12, 12)
                    smooth:       true
                    visible:      false
                }
                MultiEffect {
                    source:            statusPauseIcon
                    anchors.fill:      statusPauseIcon
                    colorization:      1.0
                    colorizationColor: "#ffcc33"
                    visible:           recordMenu.paused
                }

                SequentialAnimation on opacity {
                    running:   recordMenu.recording
                    loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                    NumberAnimation { to: 0.2; duration: 500 }
                    NumberAnimation { to: 1.0; duration: 500 }
                    onStopped: statusIndicator.opacity = 1.0
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: {
                    if (recordMenu.paused)    return I18n.t("gameoverlay.recording.paused", "PAUSA") + "  " + recordMenu.elapsedFormatted
                    if (recordMenu.recording) return I18n.t("gameoverlay.recording.rec", "REC") + "  "   + recordMenu.elapsedFormatted
                    return I18n.t("gameoverlay.recording.ready", "Listo")
                }
                color: recordMenu.paused
                    ? "#ffcc33"
                    : (recordMenu.recording ? "#ff4444" : Theme.muted)
                font.family:    Theme.fontFamily
                font.pointSize: 10
                Behavior on color {
                    enabled: !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 300 } }
            }
        }

        // ── Fila: botón grabar/detener + botón pausa/reanudar ────
        Row {
            width:   parent.width
            height:  62
            spacing: 8

            Rectangle {
                id: recBtn
                width:  recordMenu.recording ? parent.width - toggleRow.btnWidth - parent.spacing : parent.width
                height: parent.height
                radius: 12
                color: recordMenu.recording
                    ? Qt.rgba(0.92, 0.15, 0.15, 1.0)
                    : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
                border.color: recordMenu.recording
                    ? Qt.rgba(1.0, 0.35, 0.35, 0.50)
                    : (recordMenu.inputFocused && recordMenu.keyIndex === 0
                        ? Theme.accent
                        : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35))
                border.width: (recordMenu.inputFocused && recordMenu.keyIndex === 0) ? 2 : 1.5
                Behavior on color        {
                    enabled: !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 220 } }
                Behavior on border.color {
                    enabled: !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 130 } }
                Behavior on width        {
                    enabled: !GamemodeService.gamemodeActive
                     NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                Row {
                    anchors.centerIn: parent
                    spacing: 12

                    Item {
                        width:  24; height: 24
                        anchors.verticalCenter: parent.verticalCenter

                        Rectangle {
                            id:      recDot
                            visible: recordMenu.recording
                            anchors.centerIn: parent
                            width:  14; height: 14; radius: 7
                            color:  "black"

                            SequentialAnimation on opacity {
                                running:   recordMenu.recording && !recordMenu.paused
                                loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                                NumberAnimation { to: 0.25; duration: 500 }
                                NumberAnimation { to: 1.00; duration: 500 }
                                onStopped: recDot.opacity = 1.0
                            }
                        }

                        Image {
                            id:           recIcon
                            anchors.fill: parent
                            source:       Theme.iconsPath + "screen-record.svg"
                            sourceSize:   Qt.size(24, 24)
                            smooth:       true
                            visible:      false
                        }
                        MultiEffect {
                            source:            recIcon
                            anchors.fill:      recIcon
                            colorization:      1.0
                            colorizationColor: Theme.accent
                            visible:           !recordMenu.recording
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: recordMenu.recording
                            ? I18n.t("gameoverlay.recording.stop_prefix", "Detener") + "  •  " + recordMenu.elapsedFormatted
                            : I18n.t("gameoverlay.recording.start", "Iniciar grabación")
                        color: recordMenu.recording ? "black" : Theme.foreground
                        font.family:    Theme.fontFamily
                        font.pointSize: 12
                        font.weight:    Font.Medium
                        Behavior on color {
                            enabled: !GamemodeService.gamemodeActive
                             ColorAnimation { duration: 200 } }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    onEntered:    recordMenu.keyIndex = 0
                    onClicked: {
                        if (recordMenu.recording) {
                            RecordingState.stop()
                        } else {
                            if (!RecordingState.recording && recordMenu.outputDir.length > 0) {
                                RecordingState.start({
                                    highQuality: recordMenu.highQuality,
                                    noAudio:     recordMenu.noAudio,
                                    useMic:      recordMenu.useMic
                                })
                            }
                        }
                    }
                }
            }

            // ── Botón pausa / reanudar (solo visible durante recording) ────
            Rectangle {
                id: pauseBtn
                visible: recordMenu.recording
                width:  toggleRow.btnWidth
                height: parent.height
                radius: 12
                color: recordMenu.paused
                    ? Qt.rgba(1.0, 0.80, 0.20, 0.85)
                    : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22)
                border.color: (recordMenu.inputFocused && recordMenu.keyIndex === -1)
                    ? Theme.accent
                    : (recordMenu.paused
                        ? Qt.rgba(1.0, 0.85, 0.30, 0.70)
                        : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45))
                border.width: (recordMenu.inputFocused && recordMenu.keyIndex === -1) ? 2 : 1.5
                Behavior on color        {
                    enabled: !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 220 } }
                Behavior on border.color {
                    enabled: !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 130 } }

                Image {
                    id:           pauseIconImg
                    anchors.centerIn: parent
                    width:        24; height: 24
                    source:       recordMenu.paused
                        ? Theme.iconsPath + "play.svg"
                        : Theme.iconsPath + "pause.svg"
                    sourceSize:   Qt.size(24, 24)
                    smooth:       true
                    visible:      false
                }
                MultiEffect {
                    source:            pauseIconImg
                    anchors.fill:      pauseIconImg
                    colorization:      1.0
                    colorizationColor: recordMenu.paused ? "black" : Theme.foreground
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    onClicked: {
                        RecordingState.togglePause()
                    }
                }
            }
        }

        // ── Fila de toggles: -high, -na, -mic ────
        Item { width: parent.width; height: 8 }

        Row {
            id:      toggleRow
            width:   parent.width
            height:  62
            spacing: 8

            property color inactiveColor:  Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
            property color inactiveBorder: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35)
            property real  btnWidth:       (width - spacing * 2) / 3

            // ── Botón -high ────
            Rectangle {
                id: highBtn
                width:  parent.btnWidth
                height: parent.height
                radius: 12
                property bool active: recordMenu.highQuality
                color: active ? Theme.color2 : parent.inactiveColor
                border.color: (recordMenu.inputFocused && recordMenu.keyIndex === 1)
                    ? Theme.accent
                    : (active ? Theme.color2 : parent.inactiveBorder)
                border.width: (recordMenu.inputFocused && recordMenu.keyIndex === 1) ? 2 : 1.5
                opacity: recordMenu.recording ? 0.55 : 1.0
                Behavior on color        {
                    enabled: !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 180 } }
                Behavior on border.color {
                    enabled: !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 130 } }

                Image {
                    id: highIcon
                    anchors.centerIn: parent
                    source:     Theme.iconsPath + "high-quality.svg"
                    sourceSize: Qt.size(24, 24)
                    smooth:     true
                    visible:    false
                }
                MultiEffect {
                    source:            highIcon
                    anchors.fill:      highIcon
                    colorization:      1.0
                    colorizationColor: highBtn.active ? Theme.textOn(highBtn.color) : Theme.accent
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    enabled:      !recordMenu.recording
                    onEntered:    recordMenu.keyIndex = 1
                    onClicked:    RecordingConfig.highQuality = !RecordingConfig.highQuality
                }
            }

            // ── Botón -na ────
            Rectangle {
                id: naBtn
                width:  parent.btnWidth
                height: parent.height
                radius: 12
                property bool active: recordMenu.noAudio
                color: active ? Theme.color2 : parent.inactiveColor
                border.color: (recordMenu.inputFocused && recordMenu.keyIndex === 2)
                    ? Theme.accent
                    : (active ? Theme.color2 : parent.inactiveBorder)
                border.width: (recordMenu.inputFocused && recordMenu.keyIndex === 2) ? 2 : 1.5
                opacity: recordMenu.recording ? 0.55 : 1.0
                Behavior on color        {
                    enabled: !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 180 } }
                Behavior on border.color {
                    enabled: !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 130 } }

                Image {
                    id: naIcon
                    anchors.centerIn: parent
                    source:     Theme.iconsPath + "audio-volume-muted.svg"
                    sourceSize: Qt.size(24, 24)
                    smooth:     true
                    visible:    false
                }
                MultiEffect {
                    source:            naIcon
                    anchors.fill:      naIcon
                    colorization:      1.0
                    colorizationColor: naBtn.active ? Theme.textOn(naBtn.color) : Theme.accent
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    enabled:      !recordMenu.recording
                    onEntered:    recordMenu.keyIndex = 2
                    onClicked:    RecordingConfig.noAudio = !RecordingConfig.noAudio
                }
            }

            // ── Botón -mic ────
            Rectangle {
                id: micBtn
                width:  parent.btnWidth
                height: parent.height
                radius: 12
                property bool active: recordMenu.useMic
                color: active ? Theme.color2 : parent.inactiveColor
                border.color: (recordMenu.inputFocused && recordMenu.keyIndex === 3)
                    ? Theme.accent
                    : (active ? Theme.color2 : parent.inactiveBorder)
                border.width: (recordMenu.inputFocused && recordMenu.keyIndex === 3) ? 2 : 1.5
                opacity: recordMenu.recording ? 0.55 : 1.0
                Behavior on color        {
                    enabled: !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 180 } }
                Behavior on border.color {
                    enabled: !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 130 } }

                Image {
                    id: micIcon
                    anchors.centerIn: parent
                    source:     Theme.iconsPath + "microphone.svg"
                    sourceSize: Qt.size(24, 24)
                    smooth:     true
                    visible:    false
                }
                MultiEffect {
                    source:            micIcon
                    anchors.fill:      micIcon
                    colorization:      1.0
                    colorizationColor: micBtn.active ? Theme.textOn(micBtn.color) : Theme.accent
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    enabled:      !recordMenu.recording
                    onEntered:    recordMenu.keyIndex = 3
                    onClicked:    RecordingConfig.useMic = !RecordingConfig.useMic
                }
            }
        }
    }

    Item {
        id:      listHeader
        anchors {
            top:         ctrlSection.bottom
            left:        parent.left
            right:       parent.right
            topMargin:   20
            leftMargin:  20
            rightMargin: 20
        }
        height: 32

        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text:           I18n.t("gameoverlay.recording.recent", "Grabaciones recientes")
            color:          Theme.foreground
            font.family:    Theme.fontFamily
            font.pointSize: 12
            font.weight:    Font.DemiBold
        }

        // ── Botón abrir carpeta en explorador de archivos ────
        Rectangle {
            id: openFolderBtn
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width:  32
            height: 32
            radius: 8
            property bool _kbSelected: recordMenu.inputFocused && recordMenu.keyIndex === 4
            color: _kbSelected
                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.15)
                : (folderMa.containsMouse
                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.08)
                    : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.05))
            border.color: _kbSelected || folderMa.containsMouse
                ? Theme.accent
                : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.25)
            border.width: _kbSelected ? 2 : 1

            Behavior on color {
                enabled: !GamemodeService.gamemodeActive
                ColorAnimation { duration: 150 }
            }
            Behavior on border.color {
                enabled: !GamemodeService.gamemodeActive
                ColorAnimation { duration: 150 }
            }

            Image {
                id: folderIcon
                anchors.centerIn: parent
                source:     Theme.iconsPath + "folder.svg"
                sourceSize: Qt.size(16, 16)
                smooth:     true
                visible:    false
            }
            MultiEffect {
                source:            folderIcon
                anchors.fill:      folderIcon
                colorization:      1.0
                colorizationColor: (openFolderBtn._kbSelected || folderMa.containsMouse) ? Theme.accent : Theme.foreground
            }

            MouseArea {
                id: folderMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape:  Qt.PointingHandCursor
                onEntered:    recordMenu.keyIndex = 4
                onClicked: {
                    openFolderProc.running = true
                    recordMenu.overlayCloseRequested()
                }
            }
        }
    }

    Text {
        visible: recordMenu.videoModel.length === 0
        anchors {
            top:         listHeader.bottom
            left:        parent.left
            right:       parent.right
            topMargin:   10
            leftMargin:  20
            rightMargin: 20
        }
        text:        I18n.t("gameoverlay.recording.none_in_prefix", "Sin grabaciones en") + "\n" + recordMenu.outputDir
        color:       Theme.muted
        font.family: Theme.fontFamily
        font.pointSize: 10
        lineHeight:  1.4
    }

    ListView {
        id: videoList
        anchors {
            top:       listHeader.bottom
            left:      parent.left
            right:     parent.right
            bottom:    parent.bottom
            topMargin: 8
        }
        clip:     true
        model:    recordMenu.videoModel
        spacing:  2

        delegate: Rectangle {
            width:  videoList.width
            height: 82
            radius: 4

            property bool _kbSelected: recordMenu.inputFocused && recordMenu.keyIndex === index + 5
            color: _kbSelected
                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12)
                : (vh.containsMouse
                    ? Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.06)
                    : "transparent")
            border.color: _kbSelected ? Theme.accent : "transparent"
            border.width: 1.5
            Behavior on color {
                enabled: !GamemodeService.gamemodeActive
                 ColorAnimation { duration: 120 } }

            Row {
                anchors {
                    left:           parent.left
                    verticalCenter: parent.verticalCenter
                    leftMargin:     14
                }
                spacing: 10

                Rectangle {
                    width:  100; height: 56
                    radius: 6
                    color:  Qt.rgba(Theme.foreground.r,
                                    Theme.foreground.g,
                                    Theme.foreground.b, 0.08)
                    clip:   true
                    anchors.verticalCenter: parent.verticalCenter

                    Image {
                        anchors.fill: parent
                        source:       "file://" + recordMenu.thumbDir + "/" + modelData.name + ".jpg"
                        fillMode:     Image.PreserveAspectCrop
                        smooth:       true
                        asynchronous: true
                    }
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width:   videoList.width - 138
                    spacing: 3

                    Text {
                        width:          parent.width
                        text:           modelData.name.replace(/\.[^.]+$/, "")
                        color:          Theme.foreground
                        font.family:    Theme.fontFamily
                        font.pointSize: 10
                        font.weight:    Font.Medium
                        elide:          Text.ElideRight
                    }

                    Text {
                        text:           recordMenu.fmtDate(modelData.ts)
                        color:          Theme.muted
                        font.family:    Theme.fontFamily
                        font.pointSize: 9
                    }

                    Row {
                        spacing: 10
                        Text {
                            text:           recordMenu.fmtDur(modelData.dur)
                            color:          Theme.muted
                            font.family:    Theme.fontFamily
                            font.pointSize: 9
                        }
                        Text {
                            text:           recordMenu.fmtSize(modelData.size)
                            color:          Theme.muted
                            font.family:    Theme.fontFamily
                            font.pointSize: 9
                        }
                    }
                }
            }

            MouseArea {
                id:           vh
                anchors.fill: parent
                hoverEnabled: true
                cursorShape:  Qt.PointingHandCursor
                onEntered:    recordMenu.keyIndex = index + 5
                onClicked: {
                    openVideoProc.videoPath = recordMenu.outputDir + "/" + modelData.name
                    openVideoProc.running   = true
                    recordMenu.overlayCloseRequested()
                }
            }
        }
    }
}