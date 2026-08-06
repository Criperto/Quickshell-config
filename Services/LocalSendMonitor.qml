// ─────────────────────────────────────────────────────────────────────────────
// LocalSendMonitor.qml  —  Monitor de descargas de LocalSend en background
//
// Reemplaza a $HOME/.config/hypr/scripts/localsend.sh
// Corre en background si NotifOsdConfig.localsendEnabled es true.
// ─────────────────────────────────────────────────────────────────────────────

import Quickshell
import Quickshell.Io
import QtQuick
import quickshell 1.0
Scope {
    id: monitor

    Process {
        id: inotifyProc
        running: NotifOsdConfig.localsendEnabled
        command: ["/bin/sh", "-c", "mkdir -p ~/Descargas/localsend && exec inotifywait -m -e create ~/Descargas/localsend --format '%f' 2>/dev/null"]

        stdout: SplitParser {
            onRead: line => {
                var fileName = line.trim()
                if (fileName !== "") {
                    monitor.sendNotification(fileName)
                }
            }
        }
    }

    Process {
        id: notifyProc
        running: false
    }

    function sendNotification(fileName) {
        notifyProc.running = false
        notifyProc.command = [
            "notify-send",
            "-a", I18n.t("applets.localsend.app_name", "LocalSend"),
            I18n.t("applets.localsend.received_title", "Archivo recibido"),
            I18n.t("applets.localsend.received_body_prefix", "Recibiste:") + " " + fileName,
            "-n", "localsend",
            "-t", "3000"
        ]
        notifyProc.running = true
    }

    Component.onDestruction: {
        if (inotifyProc.running) inotifyProc.running = false
        if (notifyProc.running)  notifyProc.running  = false
    }
}
