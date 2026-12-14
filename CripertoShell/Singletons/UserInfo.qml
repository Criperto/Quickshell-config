// UserInfo.qml — username + avatar para header del sidebar de ConfigApp.
//
// Avatar: probamos AccountsService primero (estándar GNOME/KDE para foto de
// perfil del sistema), luego ~/.face como fallback. Si ninguno existe, la UI
// muestra fallback visual (círculo accent + inicial del username).

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string username: Quickshell.env("USER") ?? "user"
    readonly property string homeDir:  Quickshell.env("HOME") ?? ""
    readonly property string initial: username.length > 0 ? username.charAt(0).toUpperCase() : "?"

    readonly property string _accountsServicePath: "/var/lib/AccountsService/icons/" + username
    readonly property string _facePath:            homeDir + "/.face"

    property string avatarPath: ""
    property bool _destroyed: false

    Process {
        id: checkAvatarProc
        command: [
            "/bin/sh", "-c",
            "if [ -s \"$1\" ]; then printf 'file://%s\\n' \"$1\"; elif [ -s \"$2\" ]; then printf 'file://%s\\n' \"$2\"; fi",
            "sh", root._accountsServicePath, root._facePath
        ]
        running: true
        stdout: SplitParser {
            onRead: line => {
                if (root._destroyed) return
                var p = line.trim()
                if (p !== "") root.avatarPath = p
            }
        }
    }

    Component.onDestruction: {
        _destroyed = true
        if (checkAvatarProc.running) checkAvatarProc.running = false
    }
}
